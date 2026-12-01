import XCTest
import SwiftData
@testable import Tohum

final class IntentsTests: XCTestCase {
    func testFocusFilterShowsOnlyChosenHabits() {
        let a = UUID(), b = UUID(), c = UUID()
        let all = [a, b, c]
        XCTAssertEqual(FocusFilterStore.visible(all, ids: []) { $0 }, all)
        XCTAssertEqual(FocusFilterStore.visible(all, ids: [b]) { $0 }, [b])
        // Seçilen alışkanlık silinmişse liste boş kalmaz.
        XCTAssertEqual(FocusFilterStore.visible(all, ids: [UUID()]) { $0 }, all)
    }

    func testRemainingSkipsDoneSkippedAndUnscheduledHabits() throws {
        let context = ModelContext(try SharedStore.inMemoryContainer())
        var calendar = Calendar.current
        calendar.firstWeekday = Calendar.current.firstWeekday
        let now = Date()
        let weekday = calendar.component(.weekday, from: now)
        let otherDay = weekday % 7 + 1

        let done = Habit(name: "Yapıldı")
        let skipped = Habit(name: "Atlandı")
        let open = Habit(name: "Açık")
        let notToday = Habit(name: "Bugün değil")
        notToday.weekdaysMask = HabitSchedule.mask(for: [otherDay])
        let weeklyOpen = Habit(name: "Haftalık")
        weeklyOpen.frequency = .timesPerWeek
        weeklyOpen.timesPerWeek = 2
        [done, skipped, open, notToday, weeklyOpen].forEach(context.insert)
        HabitActions.toggleToday(done, in: context, now: now)
        HabitActions.toggleSkipToday(skipped, in: context, now: now)

        let remaining = RemainingHabitsIntent.remaining([done, skipped, open, notToday, weeklyOpen], now: now)
        XCTAssertEqual(remaining.map(\.name), ["Açık", "Haftalık"])
    }

    func testHabitEntityCopiesHabit() {
        let habit = Habit(name: "Su iç", icon: "drop")
        let entity = HabitEntity(habit)
        XCTAssertEqual(entity.id, habit.id)
        XCTAssertEqual(entity.name, "Su iç")
        XCTAssertEqual(entity.icon, "drop")
    }
}
