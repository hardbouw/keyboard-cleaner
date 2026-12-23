import Foundation

/// Decides when the user has deliberately asked to unlock.
/// Knows nothing about macOS events, so it can be unit tested.
public struct UnlockDetector {
    public enum Hold: Equatable { case commandQ, bothCommands, button }

    public struct Modifiers: Equatable {
        public var command, leftCommand, rightCommand, other: Bool
        public init(command: Bool = false, leftCommand: Bool = false,
                    rightCommand: Bool = false, other: Bool = false) {
            self.command = command
            self.leftCommand = leftCommand
            self.rightCommand = rightCommand
            self.other = other
        }
    }

    public let holdDuration: TimeInterval
    public private(set) var hold: Hold?
    private var holdStart: TimeInterval = 0
    private var keysDown: Set<Int64> = []
    private var quitKey: Int64?
    private var modifiers = Modifiers()
    private var buttonDown = false

    public init(holdDuration: TimeInterval = 2) { self.holdDuration = holdDuration }

    /// No key, Command modifier or on-screen button is being held.
    public var isIdle: Bool { keysDown.isEmpty && !modifiers.command && !buttonDown }
    public var isCommandDown: Bool { modifiers.command }

    public mutating func keyDown(_ code: Int64, isQ: Bool, modifiers: Modifiers, at now: TimeInterval) {
        keysDown.insert(code)
        if isQ { quitKey = code }
        self.modifiers = modifiers
        update(now)
    }

    public mutating func keyUp(_ code: Int64, modifiers: Modifiers, at now: TimeInterval) {
        keysDown.remove(code)
        if quitKey == code { quitKey = nil }
        self.modifiers = modifiers
        update(now)
    }

    public mutating func modifiersChanged(_ modifiers: Modifiers, at now: TimeInterval) {
        self.modifiers = modifiers
        update(now)
    }

    public mutating func setButton(_ down: Bool, at now: TimeInterval) {
        buttonDown = down
        update(now)
    }

    /// Forget everything, e.g. after macOS paused the event tap and key-ups were missed.
    public mutating func reset() { self = UnlockDetector(holdDuration: holdDuration) }

    /// 0...1; 1 means unlock.
    public func progress(at now: TimeInterval) -> Double {
        guard hold != nil else { return 0 }
        return min(1, max(0, (now - holdStart) / holdDuration))
    }

    private mutating func update(_ now: TimeInterval) {
        let next: Hold?
        if buttonDown {
            next = .button
        } else if modifiers.other {
            next = nil
        } else if modifiers.command, let q = quitKey, keysDown == [q] {
            next = .commandQ
        } else if modifiers.leftCommand, modifiers.rightCommand, keysDown.isEmpty {
            next = .bothCommands
        } else {
            next = nil
        }
        if next != hold {
            hold = next
            holdStart = now
        }
    }
}
