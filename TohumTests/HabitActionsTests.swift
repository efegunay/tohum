import XCTest
import SwiftData
@testable import Tohum

final class HabitActionsTests: XCTestCase {
    func testToggleMarksAndUnmarksToday() throws {
        let context = ModelContext(try SharedStore.inMemoryContainer())
        let habit = Habit(name: "Kitap oku")
        context.insert(habit)

        XCTAssertFalse(HabitActions.isDone(habit))
        XCTAssertTrue(HabitActions.toggleToday(habit, in: context, source: .widget))
        XCTAssertTrue(HabitActions.isDone(habit))
        XCTAssertEqual(habit.logs?.first?.sourceRaw, LogSource.widget.rawValue)

        XCTAssertFalse(HabitActions.toggleToday(habit, in: context))
        XCTAssertFalse(HabitActions.isDone(habit))
    }

    func testUnmarkRemovesDuplicateLogsFromOtherDevices() throws {
        let context = ModelContext(try SharedStore.inMemoryContainer())
        let habit = Habit(name: "Su iç")
        context.insert(habit)
        // İki cihaz aynı günü işaretleyip iCloud'da buluşmuş gibi.
        context.insert(HabitLog(habit: habit, day: Date(), source: .manual))
        context.insert(HabitLog(habit: habit, day: Date(), source: .widget))
        try context.save()
        XCTAssertEqual(habit.logs?.count, 2)

        XCTAssertFalse(HabitActions.toggleToday(habit, in: context))
        XCTAssertFalse(HabitActions.isDone(habit))
        XCTAssertEqual(habit.logs?.count, 0)
    }

    func testActiveHabitsSkipsArchivedAndKeepsOrder() throws {
        let context = ModelContext(try SharedStore.inMemoryContainer())
        let second = Habit(name: "İkinci"); second.sortOrder = 1
        let first = Habit(name: "Birinci"); first.sortOrder = 0
        let archived = Habit(name: "Arşiv"); archived.isArchived = true
        [second, first, archived].forEach(context.insert)
        try context.save()

        XCTAssertEqual(HabitActions.activeHabits(in: context).map(\.name), ["Birinci", "İkinci"])
    }

    func testSkipTodayIsNotACompletionAndCanBeUndone() throws {
        let context = ModelContext(try SharedStore.inMemoryContainer())
        let habit = Habit(name: "Spor")
        context.insert(habit)

        XCTAssertTrue(HabitActions.toggleSkipToday(habit, in: context))
        XCTAssertTrue(HabitActions.isSkipped(habit))
        XCTAssertFalse(HabitActions.isDone(habit))
        XCTAssertTrue(habit.completedDays.isEmpty)
        XCTAssertEqual(habit.skippedDays.count, 1)

        XCTAssertFalse(HabitActions.toggleSkipToday(habit, in: context))
        XCTAssertFalse(HabitActions.isSkipped(habit))
    }

    func testMarkingASkippedDayReplacesTheSkip() throws {
        let context = ModelContext(try SharedStore.inMemoryContainer())
        let habit = Habit(name: "Spor")
        context.insert(habit)
        HabitActions.toggleSkipToday(habit, in: context)

        XCTAssertTrue(HabitActions.toggleToday(habit, in: context))
        XCTAssertTrue(HabitActions.isDone(habit))
        XCTAssertFalse(HabitActions.isSkipped(habit))
        XCTAssertEqual(habit.logs?.count, 1)

        // İşaretli günde atlama hiçbir şey yapmaz.
        XCTAssertFalse(HabitActions.toggleSkipToday(habit, in: context))
        XCTAssertTrue(HabitActions.isDone(habit))
    }

    func testScheduleComesFromStoredFields() {
        let habit = Habit(name: "Koşu")
        XCTAssertEqual(habit.schedule, .everyDay)
        habit.weekdaysMask = HabitSchedule.mask(for: [2, 4])
        XCTAssertEqual(habit.schedule, .days(weekdays: [2, 4]))
        habit.frequency = .timesPerWeek
        habit.timesPerWeek = 3
        XCTAssertEqual(habit.schedule, .weekly(times: 3))
    }
}
