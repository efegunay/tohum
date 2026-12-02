import XCTest
import SwiftData
@testable import Tohum

final class OrganizeAndGoalTests: XCTestCase {
    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Istanbul")!
        return calendar
    }()

    private func day(_ month: Int, _ day: Int, hour: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour))!
    }

    // MARK: Süreli hedef

    func testGoalCountsOnlyDaysInsideItsWindow() throws {
        let completed: Set<Date> = [day(11, 30), day(12, 1), day(12, 3), day(12, 5), day(12, 20)]
        let goal = try XCTUnwrap(GoalProgress.make(
            target: 5, days: 7, startedAt: day(12, 1, hour: 14), completedDays: completed,
            now: day(12, 5, hour: 9), calendar: calendar
        ))
        // Pencere 1-7 Aralık: 30 Kasım ve 20 Aralık sayılmaz.
        XCTAssertEqual(goal.done, 3)
        XCTAssertEqual(goal.daysLeft, 3)
        XCTAssertEqual(goal.state, .active)
        XCTAssertEqual(goal.fraction, 0.6, accuracy: 0.001)
        XCTAssertFalse(goal.isStillPossible == false && goal.daysLeft >= 2, "Kalan 3 günde 2 kez daha yapılabilir")
        XCTAssertTrue(goal.isStillPossible)
    }

    func testGoalStates() throws {
        let done: Set<Date> = [day(12, 1), day(12, 2), day(12, 3)]
        let reached = try XCTUnwrap(GoalProgress.make(target: 3, days: 7, startedAt: day(12, 1), completedDays: done, now: day(12, 3), calendar: calendar))
        XCTAssertEqual(reached.state, .reached)
        XCTAssertEqual(reached.daysLeft, 0)
        XCTAssertEqual(reached.fraction, 1)

        let expired = try XCTUnwrap(GoalProgress.make(target: 5, days: 7, startedAt: day(12, 1), completedDays: done, now: day(12, 8), calendar: calendar))
        XCTAssertEqual(expired.state, .expired)
        XCTAssertEqual(expired.done, 3)

        // Süre dolduktan sonra da ulaşılmış hedef ulaşılmış kalır.
        let late = try XCTUnwrap(GoalProgress.make(target: 3, days: 7, startedAt: day(12, 1), completedDays: done, now: day(12, 30), calendar: calendar))
        XCTAssertEqual(late.state, .reached)

        let lastDay = try XCTUnwrap(GoalProgress.make(target: 5, days: 7, startedAt: day(12, 1), completedDays: done, now: day(12, 7), calendar: calendar))
        XCTAssertEqual(lastDay.state, .active)
        XCTAssertEqual(lastDay.daysLeft, 1)
        XCTAssertFalse(lastDay.isStillPossible)

        XCTAssertNil(GoalProgress.make(target: 0, days: 7, startedAt: day(12, 1), completedDays: done, calendar: calendar))
        XCTAssertNil(GoalProgress.make(target: 3, days: 7, startedAt: nil, completedDays: done, calendar: calendar))
    }

    func testReachingGoalAwardsOneBadgeAndUndoTakesItBack() throws {
        let context = ModelContext(try SharedStore.inMemoryContainer())
        let habit = Habit(name: "Kitap oku")
        context.insert(habit)
        let now = Date()
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: now)!
        habit.startGoal(target: 2, days: 7, now: yesterday)
        context.insert(HabitLog(habit: habit, day: yesterday))
        try context.save()
        XCTAssertEqual(habit.badgeCount, 0)

        HabitActions.toggleToday(habit, in: context, now: now)
        XCTAssertEqual(habit.goal?.state, .reached)
        XCTAssertEqual(habit.badgeCount, 1)
        XCTAssertNotNil(habit.goalReachedAt)

        // İşaret geri alınırsa rozet de geri alınır; yeniden işaretlenince tek rozet olur.
        HabitActions.toggleToday(habit, in: context, now: now)
        XCTAssertEqual(habit.badgeCount, 0)
        XCTAssertNil(habit.goalReachedAt)
        HabitActions.toggleToday(habit, in: context, now: now)
        XCTAssertEqual(habit.badgeCount, 1)

        // Yeni hedef başlatılınca eski rozet kalır.
        habit.startGoal(target: 5, days: 30, now: now)
        XCTAssertEqual(habit.badgeCount, 1)
        XCTAssertNil(habit.goalReachedAt)
        XCTAssertEqual(habit.goal?.state, .active)

        habit.clearGoal()
        XCTAssertNil(habit.goal)
        XCTAssertEqual(habit.badgeCount, 1)
    }

    func testCountedHabitReachesGoalThroughIncrement() throws {
        let context = ModelContext(try SharedStore.inMemoryContainer())
        let water = Habit(name: "Su iç")
        water.kind = .count
        water.targetValue = 2
        context.insert(water)
        water.startGoal(target: 1, days: 7)
        try context.save()

        HabitActions.increment(water, in: context)
        XCTAssertEqual(water.badgeCount, 0)
        HabitActions.increment(water, in: context)
        XCTAssertEqual(water.badgeCount, 1)
    }

    // MARK: Arşiv ve sıralama

    func testArchiveHidesHabitAndRestorePutsItLast() throws {
        let context = ModelContext(try SharedStore.inMemoryContainer())
        let names = ["A", "B", "C"]
        let habits = names.enumerated().map { index, name -> Habit in
            let habit = Habit(name: name)
            habit.sortOrder = index
            context.insert(habit)
            return habit
        }
        HabitActions.toggleToday(habits[0], in: context)

        HabitActions.setArchived(habits[0], true, in: context)
        XCTAssertEqual(HabitActions.activeHabits(in: context).map(\.name), ["B", "C"])
        XCTAssertEqual(habits[0].logs?.count, 1, "Arşivlenen alışkanlığın kayıtları silinmez")

        HabitActions.setArchived(habits[0], false, in: context)
        XCTAssertEqual(HabitActions.activeHabits(in: context).map(\.name), ["B", "C", "A"])
    }

    func testReorderRewritesSortOrder() throws {
        let context = ModelContext(try SharedStore.inMemoryContainer())
        let habits = ["A", "B", "C"].enumerated().map { index, name -> Habit in
            let habit = Habit(name: name)
            habit.sortOrder = index * 10
            context.insert(habit)
            return habit
        }
        HabitActions.reorder([habits[2], habits[0], habits[1]], in: context)
        XCTAssertEqual(HabitActions.activeHabits(in: context).map(\.name), ["C", "A", "B"])
        XCTAssertEqual(habits.map(\.sortOrder), [1, 2, 0])
    }

    // MARK: Renk ve simge

    func testColorFallsBackToGreenAndIconsAreUnique() {
        let habit = Habit(name: "Kitap", colorName: "olmayan-renk")
        XCTAssertEqual(habit.color, HabitColor.green.color)
        XCTAssertEqual(Habit(name: "Su", colorName: "blue").color, HabitColor.blue.color)
        XCTAssertEqual(Set(HabitIcons.all).count, HabitIcons.all.count)
        XCTAssertTrue(HabitTemplate.all.allSatisfy { HabitIcons.all.contains($0.icon) })
    }

    func testBackupKeepsGoalAndOldBackupsStillDecode() throws {
        let context = ModelContext(try SharedStore.inMemoryContainer())
        let habit = Habit(name: "Kitap oku", colorName: "purple")
        context.insert(habit)
        habit.startGoal(target: 20, days: 30)
        habit.badgeCount = 2
        try context.save()

        let file = Backup.make(in: context)
        let fresh = ModelContext(try SharedStore.inMemoryContainer())
        Backup.restore(try Backup.decode(try Backup.encode(file)), in: fresh)
        let restored = try XCTUnwrap(try fresh.fetch(FetchDescriptor<Habit>()).first)
        XCTAssertEqual(restored.goalTarget, 20)
        XCTAssertEqual(restored.goalDays, 30)
        XCTAssertEqual(restored.badgeCount, 2)
        XCTAssertEqual(restored.colorName, "purple")

        // Hedef alanları olmayan eski yedek.
        var json = try XCTUnwrap(String(data: try Backup.encode(file), encoding: .utf8))
        for key in ["goalTarget", "goalDays", "badgeCount"] {
            json = json.replacingOccurrences(of: #"\s*"\#(key)" : \d+,"#, with: "", options: .regularExpression)
        }
        json = json.replacingOccurrences(of: #"\s*"goalStartedAt" : "[^"]*","#, with: "", options: .regularExpression)
        XCTAssertFalse(json.contains("goalTarget"))
        let old = try Backup.decode(Data(json.utf8))
        XCTAssertNil(old.habits.first?.goalTarget)
        let another = ModelContext(try SharedStore.inMemoryContainer())
        Backup.restore(old, in: another)
        XCTAssertEqual(try another.fetch(FetchDescriptor<Habit>()).first?.goalTarget, 0)
    }
}
