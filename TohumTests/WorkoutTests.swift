import XCTest
@testable import Tohum

final class WorkoutTests: XCTestCase {
    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Istanbul")!
        return calendar
    }()

    private func time(_ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 2, hour: hour, minute: minute))!
    }

    func testEmptyFilterMatchesEverything() {
        XCTAssertTrue(WorkoutFilter.none.isEmpty)
        XCTAssertTrue(WorkoutFilter.none.matches(activityType: 37, start: time(23), calendar: calendar))
    }

    func testMorningWalkFilter() {
        let filter = WorkoutFilter(activityType: WorkoutKind.walking.rawValue, startMinute: 5 * 60, endMinute: 11 * 60)
        XCTAssertFalse(filter.isEmpty)
        XCTAssertTrue(filter.matches(activityType: 52, start: time(7, 30), calendar: calendar))
        XCTAssertTrue(filter.matches(activityType: 52, start: time(11, 0), calendar: calendar))
        // Akşam yürüyüşü ve sabah koşusu sayılmaz.
        XCTAssertFalse(filter.matches(activityType: 52, start: time(19), calendar: calendar))
        XCTAssertFalse(filter.matches(activityType: 37, start: time(7, 30), calendar: calendar))
    }

    func testWindowAcrossMidnight() {
        let filter = WorkoutFilter(startMinute: 22 * 60, endMinute: 2 * 60)
        XCTAssertTrue(filter.matches(activityType: 13, start: time(23, 15), calendar: calendar))
        XCTAssertTrue(filter.matches(activityType: 13, start: time(1), calendar: calendar))
        XCTAssertFalse(filter.matches(activityType: 13, start: time(12), calendar: calendar))
    }

    func testHabitFilterComesFromStoredFields() {
        let habit = Habit(name: "Sabah yürüyüşü")
        XCTAssertEqual(habit.workoutFilter, .none)
        XCTAssertNil(habit.workoutKind)
        habit.workoutTypeRaw = Int(WorkoutKind.walking.rawValue)
        habit.windowStartMinute = 300
        habit.windowEndMinute = 660
        XCTAssertEqual(habit.workoutFilter, WorkoutFilter(activityType: 52, startMinute: 300, endMinute: 660))
        XCTAssertEqual(habit.workoutKind, .walking)
        XCTAssertEqual(WorkoutRecorder.activityType(for: habit), 52)
        XCTAssertEqual(WorkoutRecorder.activityType(for: Habit(name: "Antrenman")), WorkoutKind.walking.rawValue)
    }

    func testVeryShortWorkoutsAreNotSaved() {
        let start = time(7)
        XCTAssertFalse(WorkoutRecorder.isWorthSaving(start: start, end: start.addingTimeInterval(30)))
        XCTAssertTrue(WorkoutRecorder.isWorthSaving(start: start, end: start.addingTimeInterval(60)))
    }

    func testActiveWorkoutSurvivesRestart() {
        let saved = WorkoutRecorder.active
        defer { WorkoutRecorder.active = saved }
        let workout = WorkoutRecorder.Active(habitID: UUID(), habitName: "Yürüyüş", activityType: 52, startedAt: Date(timeIntervalSince1970: 1_800_000_000))
        WorkoutRecorder.active = workout
        XCTAssertEqual(WorkoutRecorder.active, workout)
        WorkoutRecorder.discard()
        XCTAssertNil(WorkoutRecorder.active)
    }
}
