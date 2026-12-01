import XCTest
import SwiftData
@testable import Tohum

final class FocusSessionRecorderTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    private func worked(minutes: Int, of total: Int = 25) -> FocusTimerState {
        var state = FocusTimerState.countdown(minutes: total)
        state.secondsRemaining = (total - minutes) * 60
        return state
    }

    func testCompletedSessionMarksHabitAndSavesMinutes() throws {
        let context = ModelContext(try SharedStore.inMemoryContainer())
        let habit = Habit(name: "Kitap oku")
        context.insert(habit)

        let session = FocusSessionRecorder.save(
            habit: habit, startedAt: t0, endedAt: t0.addingTimeInterval(30 * 60),
            timer: worked(minutes: 25), breakSeconds: [240, 90], completed: true, in: context
        )

        XCTAssertEqual(session.habitID, habit.id)
        XCTAssertEqual(session.plannedMinutes, 25)
        XCTAssertEqual(session.actualMinutes, 25)
        XCTAssertTrue(session.completed)
        XCTAssertEqual(session.breakCount, 2)
        XCTAssertEqual(session.breakMinutes, 6)
        XCTAssertTrue(HabitActions.isDone(habit, on: t0.addingTimeInterval(30 * 60)))
        XCTAssertEqual(FocusSession.totalMinutes(for: habit.id, in: context), 25)
    }

    func testEndingEarlySavesTimeButDoesNotMarkHabit() throws {
        let context = ModelContext(try SharedStore.inMemoryContainer())
        let habit = Habit(name: "Ders çalış")
        context.insert(habit)

        let session = FocusSessionRecorder.save(
            habit: habit, startedAt: t0, endedAt: t0.addingTimeInterval(10 * 60),
            timer: worked(minutes: 10), breakSeconds: [], completed: false, in: context
        )

        XCTAssertEqual(session.actualMinutes, 10)
        XCTAssertFalse(session.completed)
        XCTAssertFalse(HabitActions.isDone(habit, on: t0))
        XCTAssertEqual(try context.fetch(FetchDescriptor<FocusSession>()).count, 1)
    }

    /// Alışkanlık zaten işaretliyse ikinci oturum işareti kaldırmamalı.
    func testCompletingTwiceKeepsHabitMarked() throws {
        let context = ModelContext(try SharedStore.inMemoryContainer())
        let habit = Habit(name: "Yaz")
        context.insert(habit)
        let end = t0.addingTimeInterval(60 * 60)

        for _ in 0..<2 {
            FocusSessionRecorder.save(
                habit: habit, startedAt: t0, endedAt: end,
                timer: worked(minutes: 25), breakSeconds: [], completed: true, in: context
            )
        }

        XCTAssertTrue(HabitActions.isDone(habit, on: end))
        XCTAssertEqual(habit.logs?.count, 1)
        XCTAssertEqual(FocusSession.totalMinutes(for: habit.id, in: context), 50)
    }

    func testStopwatchAndOverrunMinutes() throws {
        let context = ModelContext(try SharedStore.inMemoryContainer())
        let habit = Habit(name: "Çiz")
        context.insert(habit)

        var stopwatch = FocusTimerState.stopwatch
        stopwatch.elapsedSeconds = 33 * 60
        let free = FocusSessionRecorder.save(
            habit: habit, startedAt: t0, endedAt: t0, timer: stopwatch,
            breakSeconds: [], completed: false, in: context
        )
        XCTAssertEqual(free.plannedMinutes, 0)
        XCTAssertEqual(free.actualMinutes, 33)

        var overrun = worked(minutes: 25)
        overrun.isOverrun = true
        overrun.overrunSeconds = 5 * 60
        let long = FocusSessionRecorder.save(
            habit: habit, startedAt: t0, endedAt: t0, timer: overrun,
            breakSeconds: [], completed: false, in: context
        )
        XCTAssertEqual(long.actualMinutes, 30)
    }

    func testMinutesRounding() {
        XCTAssertEqual(FocusSession.minutes(fromSeconds: 0), 0)
        XCTAssertEqual(FocusSession.minutes(fromSeconds: 5), 1)
        XCTAssertEqual(FocusSession.minutes(fromSeconds: 89), 1)
        XCTAssertEqual(FocusSession.minutes(fromSeconds: 90), 2)
    }
}
