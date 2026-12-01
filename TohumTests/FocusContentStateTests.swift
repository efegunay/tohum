import XCTest
@testable import Tohum

final class FocusContentStateTests: XCTestCase {

    typealias State = FocusActivityAttributes.ContentState

    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    private func running() -> State {
        State(phase: .running, timerStart: t0, timerEnd: t0.addingTimeInterval(25 * 60),
              countsDown: true, pausedAt: nil)
    }

    func testPausedFreezesAndIsIdempotent() {
        let p1 = running().paused(at: t0.addingTimeInterval(60))
        XCTAssertEqual(p1.phase, .paused)
        XCTAssertEqual(p1.pausedAt, t0.addingTimeInterval(60))
        let p2 = p1.paused(at: t0.addingTimeInterval(120))
        XCTAssertEqual(p2, p1)
    }

    func testStartedBreakSetsOnBreak() {
        let b = running().startedBreak(at: t0.addingTimeInterval(60))
        XCTAssertEqual(b.phase, .onBreak)
        XCTAssertEqual(b.pausedAt, t0.addingTimeInterval(60))
    }

    func testResumedPreservesRemainingAndIntervalLength() {
        let original = running()
        let pausedAt = t0.addingTimeInterval(5 * 60)
        let resumeAt = pausedAt.addingTimeInterval(7 * 60)
        let r = original.startedBreak(at: pausedAt).resumed(at: resumeAt)

        XCTAssertEqual(r.phase, .running)
        XCTAssertNil(r.pausedAt)
        // Kalan süre duraklatma anındakiyle aynı.
        XCTAssertEqual(r.timerEnd.timeIntervalSince(resumeAt), original.timerEnd.timeIntervalSince(pausedAt), accuracy: 0.001)
        // Aralık uzunluğu değişmez.
        XCTAssertEqual(r.timerEnd.timeIntervalSince(r.timerStart), original.timerEnd.timeIntervalSince(original.timerStart), accuracy: 0.001)
    }

    func testResumedWithoutPauseIsNoOp() {
        let s = running()
        XCTAssertEqual(s.resumed(at: t0.addingTimeInterval(300)), s)
    }

    func testCodableRoundTrip() throws {
        let s = running().startedBreak(at: t0.addingTimeInterval(60))
        let data = try JSONEncoder().encode(s)
        let decoded = try JSONDecoder().decode(State.self, from: data)
        XCTAssertEqual(decoded, s)
    }
}
