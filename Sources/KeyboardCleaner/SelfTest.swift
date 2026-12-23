#if DEBUG
import AppKit

/// Debug builds only. Locks for at most 20 s, sends fake input and checks none of it
/// gets past the filter. Results go to the file given after `--self-test`.
@MainActor
enum SelfTest {
    private static var leaked: [UInt32: Int] = [:]
    private static var lines: [String] = []
    private static let marker: Int64 = 0x4B434C4E

    static func run(_ controller: LockController) {
        Task { @MainActor in
            await steps(controller)
            controller.unlock()
            let path = CommandLine.arguments.last!
            try? (lines.joined(separator: "\n") + "\n").write(toFile: path, atomically: true, encoding: .utf8)
            NSApp.terminate(nil)
        }
    }

    private static func check(_ name: String, _ ok: Bool, _ detail: String = "") {
        lines.append("\(ok ? "PASS" : "FAIL") \(name) \(detail)")
    }

    private static func steps(_ c: LockController) async {
        // Listens after the filter: counts only our own marked events that got through.
        let callback: CGEventTapCallBack = { _, type, event, _ in
            if event.getIntegerValueField(.eventSourceUserData) == 0x4B434C4E {
                MainActor.assumeIsolated { SelfTest.leaked[type.rawValue, default: 0] += 1 }
            }
            return Unmanaged.passUnretained(event)
        }
        guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .tailAppendEventTap, options: .listenOnly,
                                          eventsOfInterest: ~0, callback: callback, userInfo: nil) else {
            return check("listener", false, "no permission")
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)
        await sleep(0.5)
        key(105, true); key(105, false); await sleep(0.3)   // F13: control, proves the listener works
        check("control: events seen when unlocked", !leaked.isEmpty, "\(leaked)")
        leaked = [:]

        c.lock(pointer: true, seconds: 20)
        check("locks", c.isLocked, c.notice ?? "")
        guard c.isLocked else { return }
        await sleep(1)
        for code in [0, 36, 49, 53, 105] as [CGKeyCode] { key(code, true); key(code, false) }
        key(48, true, .maskCommand); key(48, false, .maskCommand)
        let p = CGEvent(source: nil)!.location
        for type in [CGEventType.mouseMoved, .leftMouseDown, .leftMouseUp] {
            post(CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: p, mouseButton: .left))
        }
        post(CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: 5, wheel2: 0, wheel3: 0))
        await sleep(0.5)
        check("keys, clicks and scrolling blocked", leaked.isEmpty, "\(leaked)")

        for screen in NSScreen.screens {
            check("black window covers screen", NSApp.windows.contains { $0 is ShieldWindow && $0.isVisible && $0.frame == screen.frame })
        }
        let calculator = URL(fileURLWithPath: "/System/Applications/Calculator.app")
        let wasRunning = !NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.calculator").isEmpty
        if !wasRunning {
            let config = NSWorkspace.OpenConfiguration()
            config.activates = true
            let app = try? await NSWorkspace.shared.openApplication(at: calculator, configuration: config)
            await sleep(2)
            let list = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]] ?? []
            let mine = list.firstIndex { ($0[kCGWindowOwnerPID as String] as? Int32) == getpid() }
            let theirs = list.firstIndex { ($0[kCGWindowOwnerPID as String] as? Int32) == app?.processIdentifier }
            check("stays above a newly opened app", mine != nil && (theirs == nil || mine! < theirs!), "ours \(String(describing: mine)), theirs \(String(describing: theirs))")
            check("keeps focus", NSApp.isActive)
            app?.terminate()
        }

        key(12, true, .maskCommand); await sleep(0.3); key(12, false, .maskCommand)
        flags(55, []); await sleep(2.5)
        check("quick cmd-Q does not unlock", c.isLocked)
        key(12, true, .maskCommand); await sleep(2.4)
        check("still blocking until keys are released", c.isLocked && c.overlay.releasing)
        key(12, false, .maskCommand); flags(55, []); await sleep(0.4)
        check("holding cmd-Q unlocks", !c.isLocked)
        check("nothing leaked", leaked.isEmpty, "\(leaked)")

        c.lock(pointer: false, seconds: 60)
        flags(54, CGEventFlags(rawValue: CGEventFlags.maskCommand.rawValue | 0x18)); await sleep(2.3)
        flags(54, []); await sleep(0.4)
        check("holding both cmd keys unlocks", !c.isLocked)
        c.lock(pointer: false, seconds: 1.5); await sleep(2)
        check("timer unlocks", !c.isLocked)
    }

    private static func sleep(_ s: Double) async { try? await Task.sleep(for: .seconds(s)) }
    private static func post(_ e: CGEvent?) {
        e?.setIntegerValueField(.eventSourceUserData, value: marker)
        e?.post(tap: .cghidEventTap)
    }
    private static func key(_ code: CGKeyCode, _ down: Bool, _ f: CGEventFlags = []) {
        let e = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: down)
        e?.flags = f
        post(e)
    }
    private static func flags(_ code: CGKeyCode, _ f: CGEventFlags) {
        let e = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: !f.isEmpty)
        e?.type = .flagsChanged
        e?.flags = f
        post(e)
    }
}
#endif
