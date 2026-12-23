import AppKit

/// A system-wide event filter that discards input before any app sees it.
/// Nothing is recorded: events are only passed to `onEvent` for unlock detection.
/// If this process dies, macOS removes the filter and input works again.
@MainActor
final class InputBlocker {
    private static let keyboardTypes: [UInt32] = [10, 11, 12]          // key down, key up, modifiers
    private static let systemDefined: UInt32 = 14                      // media, brightness, etc.
    private static let pointerTypes: [UInt32] = [
        1, 2, 3, 4, 5, 6, 7, 25, 26, 27,                               // buttons, movement, drags
        22, 23, 24,                                                    // scroll, tablet
        18, 19, 20, 29, 30, 31, 32, 34, 37, 38,                        // gestures, swipes, pressure
    ]

    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var lockPointer = false
    var onEvent: ((CGEventType, CGEvent) -> Void)?
    var onInterrupted: (() -> Void)?

    var isRunning: Bool { tap.map { CGEvent.tapIsEnabled(tap: $0) } ?? false }

    func start(lockPointer: Bool) -> Bool {
        stop()
        self.lockPointer = lockPointer
        let types = Self.keyboardTypes + [Self.systemDefined] + (lockPointer ? Self.pointerTypes : [])
        let mask = types.reduce(CGEventMask(0)) { $0 | (1 << CGEventMask($1)) }
        let callback: CGEventTapCallBack = { _, type, event, info in
            let blocker = Unmanaged<InputBlocker>.fromOpaque(info!).takeUnretainedValue()
            // The source is on the main run loop, so this is always the main thread.
            let pass = MainActor.assumeIsolated { blocker.shouldPass(type, event) }
            return pass ? Unmanaged.passUnretained(event) : nil
        }
        guard let tap = CGEvent.tapCreate(
            tap: .cghidEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: mask, callback: callback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return false }
        self.tap = tap
        source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        return true
    }

    func stop() {
        if let tap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        tap = nil
        source = nil
    }

    private func shouldPass(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            onInterrupted?()
            return true
        }
        if type.rawValue == Self.systemDefined && !lockPointer {
            // Subtype 7 is extra mouse-button data; keep it when the pointer is unlocked.
            return NSEvent(cgEvent: event)?.subtype.rawValue == 7
        }
        onEvent?(type, event)
        return false
    }
}
