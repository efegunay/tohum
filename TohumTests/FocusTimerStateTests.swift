import XCTest
@testable import Tohum

final class FocusTimerStateTests: XCTestCase {

    typealias Live = FocusActivityAttributes.ContentState
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    private func countdown(minutes: Int) -> FocusTimerState {
        FocusTimerState(isStopwatch: false, totalSeconds: minutes * 60, secondsRemaining: minutes * 60)
    }

    // MARK: - Y1: "Bitir" eski değerlerle kaydedilmemeli

    /// 25 dk başlat, hemen arka plana at, 20 dk sonra kilit ekranından Bitir.
    func testCatchUpFromLiveActivityBeforeFinish() {
        var state = countdown(minutes: 25)
        let live = state.liveState(.running, now: t0)
        // Uygulama askıdaydı: @State hiç ilerlemedi.
        XCTAssertEqual(state.workedSeconds, 0)

        state.catchUp(live: live, runAnchor: t0, isRunning: true, now: t0.addingTimeInterval(20 * 60))
        XCTAssertEqual(state.secondsRemaining, 5 * 60)
        XCTAssertEqual(state.workedSeconds, 20 * 60)
    }

    func testCatchUpWithoutLiveActivityUsesRunAnchor() {
        var state = countdown(minutes: 25)
        state.catchUp(live: nil, runAnchor: t0, isRunning: true, now: t0.addingTimeInterval(20 * 60))
        XCTAssertEqual(state.workedSeconds, 20 * 60)
    }

    func testCatchUpPastEndCapsAtPlannedDuration() {
        var state = countdown(minutes: 25)
        let live = state.liveState(.running, now: t0)
        state.catchUp(live: live, runAnchor: t0, isRunning: true, now: t0.addingTimeInterval(40 * 60))
        XCTAssertEqual(state.secondsRemaining, 0)
        XCTAssertEqual(state.workedSeconds, 25 * 60)
        XCTAssertFalse(state.isOverrun)
    }

    func testCatchUpWhilePausedUsesPauseMoment() {
        var state = countdown(minutes: 25)
        let running = state.liveState(.running, now: t0)
        let paused = running.paused(at: t0.addingTimeInterval(10 * 60))
        state.catchUp(live: paused, runAnchor: nil, isRunning: false, now: t0.addingTimeInterval(60 * 60))
        XCTAssertEqual(state.workedSeconds, 10 * 60)
    }

    func testCatchUpStopwatch() {
        var state = FocusTimerState(isStopwatch: true, totalSeconds: 0, secondsRemaining: 0)
        let live = state.liveState(.running, now: t0)
        state.catchUp(live: live, runAnchor: t0, isRunning: true, now: t0.addingTimeInterval(33 * 60))
        XCTAssertEqual(state.workedSeconds, 33 * 60)
    }

    func testCatchUpNotRunningWithoutLiveKeepsValues() {
        var state = countdown(minutes: 25)
        state.secondsRemaining = 15 * 60
        state.catchUp(live: nil, runAnchor: t0, isRunning: false, now: t0.addingTimeInterval(60 * 60))
        XCTAssertEqual(state.workedSeconds, 10 * 60)
    }

    // MARK: - advance

    func testAdvanceReportsEndOnce() {
        var state = countdown(minutes: 1)
        XCTAssertFalse(state.advance(runAnchor: t0, now: t0.addingTimeInterval(30)))
        XCTAssertEqual(state.secondsRemaining, 30)
        XCTAssertTrue(state.advance(runAnchor: t0, now: t0.addingTimeInterval(60)))
        XCTAssertEqual(state.secondsRemaining, 0)
    }

    func testAnchorOffsetMatchesMode() {
        var state = countdown(minutes: 25)
        state.secondsRemaining = 20 * 60
        XCTAssertEqual(state.anchorOffset, 5 * 60)
        state.isOverrun = true
        state.overrunSeconds = 90
        XCTAssertEqual(state.anchorOffset, 90)
        XCTAssertEqual(state.workedSeconds, 5 * 60 + 90)
    }

    // MARK: - Y2: overrun'da mola / duraklatma

    private func overrun(seconds: Int) -> FocusTimerState {
        var s = countdown(minutes: 25)
        s.secondsRemaining = 0
        s.isOverrun = true
        s.overrunSeconds = seconds
        return s
    }

    func testOverrunLiveStateKeepsRequestedFrozenPhase() {
        let s = overrun(seconds: 120)
        let onBreak = s.liveState(.onBreak, now: t0)
        XCTAssertEqual(onBreak.phase, .onBreak)
        XCTAssertEqual(onBreak.pausedAt, t0)
        XCTAssertFalse(onBreak.countsDown)
        XCTAssertTrue(onBreak.isOverrun)

        let paused = s.liveState(.paused, now: t0)
        XCTAssertEqual(paused.phase, .paused)
        XCTAssertEqual(paused.pausedAt, t0)

        let running = s.liveState(.running, now: t0)
        XCTAssertEqual(running.phase, .overrun)
        XCTAssertNil(running.pausedAt)
        XCTAssertEqual(t0.timeIntervalSince(running.timerStart), 120, accuracy: 0.001)
    }

    func testCountdownLiveStateHasNoOverrunFlag() {
        let live = countdown(minutes: 25).liveState(.running, now: t0)
        XCTAssertEqual(live.phase, .running)
        XCTAssertTrue(live.countsDown)
        XCTAssertFalse(live.isOverrun)
    }

    func testReconcileNeverRunsAFrozenState() {
        // Eski sürümün yazdığı durum: faz .overrun ama pausedAt dolu.
        let legacy = Live(phase: .overrun, timerStart: t0, timerEnd: t0.addingTimeInterval(7200),
                          countsDown: false, pausedAt: t0.addingTimeInterval(60), isOverrun: true)
        XCTAssertEqual(FocusTimerState.reconcileAction(live: legacy, isOnBreak: false, isRunning: false, now: t0), .none)
        XCTAssertEqual(FocusTimerState.reconcileAction(live: legacy, isOnBreak: false, isRunning: true, now: t0), .freeze)
        // Yerel mola açıkken donmuş durum molayı sessizce kapatmamalı.
        XCTAssertEqual(FocusTimerState.reconcileAction(live: legacy, isOnBreak: true, isRunning: false, now: t0), .none)
    }

    func testReconcileInAppOverrunPauseStaysPaused() {
        let paused = overrun(seconds: 120).liveState(.paused, now: t0)
        XCTAssertEqual(FocusTimerState.reconcileAction(live: paused, isOnBreak: false, isRunning: false, now: t0), .none)
    }

    func testReconcileInAppOverrunBreakStaysOnBreak() {
        let onBreak = overrun(seconds: 120).liveState(.onBreak, now: t0)
        XCTAssertEqual(FocusTimerState.reconcileAction(live: onBreak, isOnBreak: true, isRunning: false, now: t0), .none)
    }

    func testReconcileLockScreenBreakEntersLocalBreak() {
        let running = countdown(minutes: 25).liveState(.running, now: t0)
        let onBreak = running.startedBreak(at: t0.addingTimeInterval(300))
        XCTAssertEqual(FocusTimerState.reconcileAction(live: onBreak, isOnBreak: false, isRunning: true, now: t0),
                       .enterBreak(startedAt: t0.addingTimeInterval(300)))
    }

    func testReconcileRunningStateRuns() {
        let running = overrun(seconds: 10).liveState(.running, now: t0)
        XCTAssertEqual(FocusTimerState.reconcileAction(live: running, isOnBreak: true, isRunning: false, now: t0), .run)
    }

    /// Kilit ekranından overrun'da mola → molayı bitir: geri sayım değil overrun
    /// devam eder, mola süresi overrun'a yazılmaz.
    func testLockScreenBreakDuringOverrunResumesOverrun() {
        let s = overrun(seconds: 120)
        let running = s.liveState(.running, now: t0)

        let (onBreak, noBreak) = running.toggled(at: t0.addingTimeInterval(60))
        XCTAssertNil(noBreak)
        XCTAssertEqual(onBreak.phase, .onBreak)

        let (resumed, breakSeconds) = onBreak.toggled(at: t0.addingTimeInterval(60 + 600))
        XCTAssertEqual(breakSeconds, 600)
        XCTAssertEqual(resumed.phase, .overrun)
        XCTAssertFalse(resumed.countsDown)
        XCTAssertNil(resumed.pausedAt)

        // Uygulama öne gelince overrun sayacı mola hariç 120 + 60 sn olmalı.
        var local = s
        local.sync(from: resumed, now: t0.addingTimeInterval(660))
        XCTAssertEqual(local.overrunSeconds, 180)
        XCTAssertEqual(FocusTimerState.reconcileAction(live: resumed, isOnBreak: true, isRunning: false, now: t0), .run)
    }

    func testToggleOnPausedResumesWithoutBreakRecord() {
        let paused = countdown(minutes: 25).liveState(.paused, now: t0)
        let (resumed, breakSeconds) = paused.toggled(at: t0.addingTimeInterval(100))
        XCTAssertNil(breakSeconds)
        XCTAssertEqual(resumed.phase, .running)
    }

    // MARK: - Tohum eklemeleri

    /// Geri sayımın aralığı tüm süreyi kapsar; kilit ekranındaki halka doğru oranda dolar.
    func testCountdownLiveStateSpansWholeDuration() {
        var state = countdown(minutes: 25)
        state.secondsRemaining = 10 * 60
        let live = state.liveState(.running, now: t0)
        XCTAssertEqual(live.timerEnd.timeIntervalSince(live.timerStart), 25 * 60, accuracy: 0.001)
        XCTAssertEqual(live.timerEnd.timeIntervalSince(t0), 10 * 60, accuracy: 0.001)
    }

    func testProgressAndDisplay() {
        var state = countdown(minutes: 20)
        XCTAssertEqual(state.progress, 1)
        state.secondsRemaining = 5 * 60
        XCTAssertEqual(state.progress, 0.25, accuracy: 0.0001)
        XCTAssertEqual(state.displaySeconds, 5 * 60)
        XCTAssertEqual(FocusTimerState.stopwatch.progress, 1)
    }
}
