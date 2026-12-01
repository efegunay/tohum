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

    func testActiveHabitsSkipsArchivedAndKeepsOrder() throws {
        let context = ModelContext(try SharedStore.inMemoryContainer())
        let second = Habit(name: "İkinci"); second.sortOrder = 1
        let first = Habit(name: "Birinci"); first.sortOrder = 0
        let archived = Habit(name: "Arşiv"); archived.isArchived = true
        [second, first, archived].forEach(context.insert)
        try context.save()

        XCTAssertEqual(HabitActions.activeHabits(in: context).map(\.name), ["Birinci", "İkinci"])
    }
}
