import AppKit
import Carbon.HIToolbox
import UnlockCore

@MainActor
final class LockController: ObservableObject {
    @Published private(set) var isLocked = false
    @Published var notice: String?

    let overlay = OverlayModel()
    private let blocker = InputBlocker()
    private var detector = UnlockDetector()
    private var windows: [ShieldWindow] = []
    private var timer: Timer?
    private var activity: NSObjectProtocol?
    private var localMonitor: Any?
    private var lockPointer = false
    private var deadline: TimeInterval = 0
    private var hintUntil: TimeInterval = 0
    private var releaseDeadline: TimeInterval?
    private var nextSlowCheck: TimeInterval = 0
    private var lastMouse = NSPoint.zero
    private var savedOptions: NSApplication.PresentationOptions = []
    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    init() {
        blocker.onEvent = { [weak self] in self?.handle($0, $1) }
        blocker.onInterrupted = { [weak self] in self?.detector.reset() }

        let workspace = NSWorkspace.shared.notificationCenter
        // Never leave input blocked at the macOS lock screen or after sleep.
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.sessionDidResignActiveNotification] {
            observe(workspace, name) { $0.unlock(notice: "Unlocked because the Mac slept or switched user.") }
        }
        observe(DistributedNotificationCenter.default(), Notification.Name("com.apple.screenIsLocked")) {
            $0.unlock(notice: "Unlocked because the macOS lock screen appeared.")
        }
        observe(workspace, NSWorkspace.didActivateApplicationNotification) { $0.keepInFront() }
        observe(workspace, NSWorkspace.activeSpaceDidChangeNotification) { $0.keepInFront() }
        observe(.default, NSApplication.didChangeScreenParametersNotification) {
            if $0.isLocked { $0.showWindows() }
        }
    }

    private func observe(_ center: NotificationCenter, _ name: Notification.Name,
                         _ action: @escaping @MainActor (LockController) -> Void) {
        center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { if let self { action(self) } }
        }
    }

    // MARK: Lock and unlock

    func lock(pointer: Bool, seconds: TimeInterval) {
        guard !isLocked else { return }
        notice = nil
        guard AXIsProcessTrusted() else {
            notice = "Allow Accessibility access first."
            return
        }
        if IsSecureEventInputEnabled() {
            notice = "\(Self.secureInputOwner() ?? "Another app") is protecting a password field, "
                + "so the keyboard can't be fully locked. Close that field and try again."
            return
        }
        detector.reset()
        guard blocker.start(lockPointer: pointer) else {
            notice = "macOS refused the input lock. Turn Accessibility access off and on again for Keyboard Cleaner."
            return
        }
        isLocked = true
        lockPointer = pointer
        deadline = now + seconds
        hintUntil = now + 5
        nextSlowCheck = 0
        releaseDeadline = nil
        lastMouse = NSEvent.mouseLocation
        overlay.message = nil
        overlay.progress = 0
        overlay.releasing = false
        overlay.hintVisible = true
        overlay.showsButton = !pointer
        overlay.onButton = { [weak self] down in
            guard let self else { return }
            self.detector.setButton(down, at: self.now)
        }

        NSApp.activate(ignoringOtherApps: true)
        savedOptions = NSApp.presentationOptions
        NSApp.presentationOptions = [.hideDock, .hideMenuBar, .disableAppleMenu, .disableProcessSwitching,
                                     .disableForceQuit, .disableSessionTermination, .disableHideApplication]
        showWindows()
        if pointer {
            CGAssociateMouseAndMouseCursorPosition(0)
            NSCursor.hide()
        } else {
            NSCursor.setHiddenUntilMouseMoves(true)
        }
        activity = ProcessInfo.processInfo.beginActivity(
            options: [.userInitiated, .idleDisplaySleepDisabled, .idleSystemSleepDisabled],
            reason: "Keyboard cleaning")
        // Only sees keys the filter could not catch (another app turned on secure input).
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp, .flagsChanged]) { [weak self] event in
            MainActor.assumeIsolated {
                if let cg = event.cgEvent { self?.handle(cg.type, cg) }
            }
            return nil
        }
        let timer = Timer(timeInterval: 1 / 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func unlock(notice: String? = nil) {
        guard isLocked else { return }
        isLocked = false
        blocker.stop()
        timer?.invalidate()
        timer = nil
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
        localMonitor = nil
        if lockPointer {
            CGAssociateMouseAndMouseCursorPosition(1)
            NSCursor.unhide()
        }
        NSApp.presentationOptions = savedOptions
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = nil
        closeWindows()
        self.notice = notice
    }

    // MARK: While locked

    private func handle(_ type: CGEventType, _ event: CGEvent) {
        let flags = event.flags
        let modifiers = UnlockDetector.Modifiers(
            command: flags.contains(.maskCommand),
            leftCommand: flags.rawValue & 0x08 != 0,
            rightCommand: flags.rawValue & 0x10 != 0,
            other: !flags.isDisjoint(with: [.maskShift, .maskControl, .maskAlternate]))
        let code = event.getIntegerValueField(.keyboardEventKeycode)
        switch type {
        case .keyDown: detector.keyDown(code, isQ: Self.isQ(event, code), modifiers: modifiers, at: now)
        case .keyUp: detector.keyUp(code, modifiers: modifiers, at: now)
        case .flagsChanged: detector.modifiersChanged(modifiers, at: now)
        default: break
        }
    }

    /// Follows the keyboard layout; non-Latin layouts use the physical Q position.
    private static func isQ(_ event: CGEvent, _ code: Int64) -> Bool {
        guard let c = NSEvent(cgEvent: event)?.charactersIgnoringModifiers?.lowercased().first else {
            return code == Int64(kVK_ANSI_Q)
        }
        return c == "q" || (!c.isASCII && code == Int64(kVK_ANSI_Q))
    }

    private func tick() {
        let now = now
        if let releaseDeadline {
            // Keep blocking until ⌘Q is let go, or its repeats would quit an app.
            if detector.isIdle || now >= releaseDeadline { unlock() }
            return
        }
        let progress = detector.progress(at: now)
        if progress >= 1 {
            overlay.releasing = true
            releaseDeadline = now + 5
            return
        }
        if overlay.progress != progress { overlay.progress = progress }

        let remaining = deadline - now
        if remaining <= 0 { return unlock(notice: "Unlocked by the timer.") }

        if !lockPointer, NSEvent.mouseLocation != lastMouse {
            lastMouse = NSEvent.mouseLocation
            hintUntil = now + 3
        }
        if detector.isCommandDown { hintUntil = max(hintUntil, now + 1) }
        let hint = now < hintUntil
        if overlay.hintVisible != hint { overlay.hintVisible = hint }

        var message: String?
        if IsSecureEventInputEnabled() { message = "Another app opened a password field. Keys may not be fully locked." }
        if remaining <= 10 { message = "Unlocking in \(Int(remaining.rounded(.up)))" }
        if overlay.message != message { overlay.message = message }

        if now >= nextSlowCheck {
            nextSlowCheck = now + 0.5
            if !AXIsProcessTrusted() || !blocker.isRunning {
                return unlock(notice: "Unlocked because macOS turned off the input lock.")
            }
            keepInFront()
        }
    }

    private func keepInFront() {
        guard isLocked, !NSApp.isActive else { return }
        NSApp.activate(ignoringOtherApps: true)
        windows.forEach { $0.orderFrontRegardless() }
        windows.first?.makeKey()
    }

    private func showWindows() {
        let old = windows
        windows = NSScreen.screens.map { ShieldWindow(screen: $0, model: overlay) }
        windows.forEach { $0.orderFrontRegardless() }
        windows.first?.makeKeyAndOrderFront(nil)
        old.forEach { $0.close() }
    }

    private func closeWindows() {
        windows.forEach { $0.close() }
        windows = []
    }

    private static func secureInputOwner() -> String? {
        guard let session = CGSessionCopyCurrentDictionary() as? [String: Any],
              let pid = session["kCGSSessionSecureInputPID"] as? Int32 else { return nil }
        return NSRunningApplication(processIdentifier: pid)?.localizedName
    }
}
