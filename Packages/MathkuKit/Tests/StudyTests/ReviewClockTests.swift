import XCTest
import Model
@testable import Study

final class ReviewClockTests: XCTestCase {
    func testOnlyForegroundTimeCountsForGood() {
        var clock = ReviewClock()
        clock.enterForeground(at: 100)
        clock.leaveForeground(at: 110)
        clock.enterForeground(at: 200)
        XCTAssertFalse(clock.permits(.good, at: 204))
        XCTAssertTrue(clock.permits(.good, at: 205))
        XCTAssertTrue(clock.permits(.again, at: 200))
        XCTAssertTrue(clock.permits(.hard, at: 200))
    }

    func testRepeatedLifecycleEventsDoNotResetOrAddTime() {
        var clock = ReviewClock()
        clock.enterForeground(at: 1)
        clock.enterForeground(at: 9)
        clock.leaveForeground(at: 11)
        clock.leaveForeground(at: 100)
        XCTAssertFalse(clock.permits(.good, at: 1000))
        clock.enterForeground(at: 1000)
        XCTAssertTrue(clock.permits(.good, at: 1005))
    }

    func testProtectionCanBeDisabled() {
        XCTAssertTrue(ReviewClock(protectionEnabled: false).permits(.good, at: 0))
    }
}
