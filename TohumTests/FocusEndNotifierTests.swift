import XCTest
@testable import Tohum

final class FocusEndNotifierTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_000_000)

    func testRunningCountdownFiresAtEnd() {
        let state = FocusTimerState.countdown(minutes: 25).liveState(.running, now: now)
        XCTAssertEqual(FocusEndNotifier.fireDate(for: state, now: now), now.addingTimeInterval(25 * 60))
    }

    func testPausedOrBreakDoesNotFire() {
        let timer = FocusTimerState.countdown(minutes: 25)
        XCTAssertNil(FocusEndNotifier.fireDate(for: timer.liveState(.paused, now: now), now: now))
        XCTAssertNil(FocusEndNotifier.fireDate(for: timer.liveState(.onBreak, now: now), now: now))
    }

    func testResumeFromLockScreenFiresAtShiftedEnd() {
        let paused = FocusTimerState.countdown(minutes: 25).liveState(.paused, now: now)
        let resumed = paused.toggled(at: now.addingTimeInterval(120)).0
        XCTAssertEqual(FocusEndNotifier.fireDate(for: resumed, now: now.addingTimeInterval(120)),
                       now.addingTimeInterval(120 + 25 * 60))
    }

    func testStopwatchOverrunAndPastEndDoNotFire() {
        XCTAssertNil(FocusEndNotifier.fireDate(for: FocusTimerState.stopwatch.liveState(.running, now: now), now: now))
        var over = FocusTimerState.countdown(minutes: 1)
        over.isOverrun = true
        XCTAssertNil(FocusEndNotifier.fireDate(for: over.liveState(.running, now: now), now: now))
        let running = FocusTimerState.countdown(minutes: 1).liveState(.running, now: now)
        XCTAssertNil(FocusEndNotifier.fireDate(for: running, now: now.addingTimeInterval(61)))
        XCTAssertNil(FocusEndNotifier.fireDate(for: nil, now: now))
    }
}
