import XCTest
@testable import RangentBridge

final class InputAdapterTests: XCTestCase {
    func testKeyboardPlanUsesReturnKeyForNewline() {
        let plan = InputAdapter.keyboardPlan(for: "a\nb")

        XCTAssertEqual(plan, [
            KeyboardStroke.unicode("a"),
            KeyboardStroke.keyCode(36),
            KeyboardStroke.unicode("b")
        ])
    }

    func testKeyboardPlanUsesTabKeyForTab() {
        let plan = InputAdapter.keyboardPlan(for: "a\tb")

        XCTAssertEqual(plan, [
            KeyboardStroke.unicode("a"),
            KeyboardStroke.keyCode(48),
            KeyboardStroke.unicode("b")
        ])
    }
}
