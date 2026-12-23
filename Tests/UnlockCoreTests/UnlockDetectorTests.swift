import XCTest
@testable import UnlockCore

final class UnlockDetectorTests: XCTestCase {
    typealias M = UnlockDetector.Modifiers
    let cmd = M(command: true, leftCommand: true)
    let both = M(command: true, leftCommand: true, rightCommand: true)

    func testHoldingCommandQUnlocksAfterTwoSeconds() {
        var d = UnlockDetector()
        d.modifiersChanged(cmd, at: 0)
        d.keyDown(12, isQ: true, modifiers: cmd, at: 1)
        XCTAssertEqual(d.progress(at: 2), 0.5)
        XCTAssertEqual(d.progress(at: 3), 1)
    }

    func testAutorepeatDoesNotRestartHold() {
        var d = UnlockDetector()
        d.keyDown(12, isQ: true, modifiers: cmd, at: 0)
        d.keyDown(12, isQ: true, modifiers: cmd, at: 1)
        XCTAssertEqual(d.progress(at: 2), 1)
    }

    func testQuickPressDoesNotUnlock() {
        var d = UnlockDetector()
        d.keyDown(12, isQ: true, modifiers: cmd, at: 0)
        d.keyUp(12, modifiers: cmd, at: 0.2)
        XCTAssertEqual(d.progress(at: 10), 0)
    }

    func testAnotherKeyCancelsAndHoldRestartsWhenReleased() {
        var d = UnlockDetector()
        d.keyDown(12, isQ: true, modifiers: cmd, at: 0)
        d.keyDown(13, isQ: false, modifiers: cmd, at: 1.5)
        XCTAssertEqual(d.progress(at: 5), 0)
        d.keyUp(13, modifiers: cmd, at: 5)
        XCTAssertEqual(d.progress(at: 6), 0.5)
    }

    func testOtherModifierCancels() {
        var d = UnlockDetector()
        d.keyDown(12, isQ: true, modifiers: M(command: true, other: true), at: 0)
        XCTAssertEqual(d.progress(at: 5), 0)
    }

    func testQWithoutCommandDoesNothing() {
        var d = UnlockDetector()
        d.keyDown(12, isQ: true, modifiers: M(), at: 0)
        XCTAssertEqual(d.progress(at: 5), 0)
    }

    func testBothCommandsUnlockButOneDoesNot() {
        var d = UnlockDetector()
        d.modifiersChanged(cmd, at: 0)
        XCTAssertEqual(d.progress(at: 5), 0)
        d.modifiersChanged(both, at: 5)
        XCTAssertEqual(d.progress(at: 7), 1)
    }

    func testBothCommandsWithAKeyDoesNothing() {
        var d = UnlockDetector()
        d.keyDown(49, isQ: false, modifiers: both, at: 0)
        XCTAssertEqual(d.progress(at: 5), 0)
    }

    func testButtonAndReset() {
        var d = UnlockDetector()
        d.setButton(true, at: 0)
        XCTAssertEqual(d.progress(at: 2), 1)
        XCTAssertFalse(d.isIdle)
        d.reset()
        XCTAssertTrue(d.isIdle)
        XCTAssertEqual(d.progress(at: 9), 0)
    }
}
