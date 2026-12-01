import XCTest
import SwiftData
@testable import Tohum

final class HabitKindTests: XCTestCase {
    private func makeContext() throws -> ModelContext {
        ModelContext(try SharedStore.inMemoryContainer())
    }

    func testCountedHabitCompletesWhenTargetIsReached() throws {
        let context = try makeContext()
        let water = Habit(name: "Su")
        water.kind = .count
        water.targetValue = 3
        context.insert(water)

        XCTAssertEqual(HabitActions.increment(water, in: context), 1)
        XCTAssertEqual(HabitActions.increment(water, in: context), 2)
        XCTAssertFalse(HabitActions.isDone(water))
        XCTAssertTrue(water.completedDays.isEmpty)
        XCTAssertEqual(water.countToday(), 2)
        XCTAssertEqual(water.logs?.count, 1)

        XCTAssertEqual(HabitActions.increment(water, in: context), 3)
        XCTAssertTrue(HabitActions.isDone(water))
        XCTAssertEqual(water.currentStreak, 1)

        // Bir azaltınca gün yeniden açılır; sıfıra inince kayıt kalmaz.
        HabitActions.increment(water, by: -1, in: context)
        XCTAssertFalse(HabitActions.isDone(water))
        HabitActions.increment(water, by: -5, in: context)
        XCTAssertEqual(water.countToday(), 0)
        XCTAssertEqual(water.logs?.count, 0)
    }

    func testTogglingACountedHabitFillsOrClearsTheDay() throws {
        let context = try makeContext()
        let water = Habit(name: "Su")
        water.kind = .count
        water.targetValue = 8
        context.insert(water)
        HabitActions.increment(water, in: context)

        XCTAssertTrue(HabitActions.toggleToday(water, in: context))
        XCTAssertEqual(water.countToday(), 8)
        XCTAssertFalse(HabitActions.toggleToday(water, in: context))
        XCTAssertEqual(water.countToday(), 0)
    }

    func testQuitHabitHoldsEveryDayUntilASlip() throws {
        let context = try makeContext()
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let smoke = Habit(name: "Sigara")
        smoke.kind = .quit
        smoke.createdAt = calendar.date(byAdding: .day, value: -4, to: today)!
        context.insert(smoke)

        XCTAssertTrue(HabitActions.isDone(smoke))
        XCTAssertEqual(smoke.currentStreak, 5)
        XCTAssertFalse(HabitActions.isDone(smoke, on: calendar.date(byAdding: .day, value: -10, to: today)!))

        // Kaçamak: bugün tutmadı, sayaç sıfırlandı. Geri alınınca eski haline döner.
        XCTAssertFalse(HabitActions.toggleToday(smoke, in: context))
        XCTAssertFalse(HabitActions.isDone(smoke))
        XCTAssertEqual(smoke.currentStreak, 0)
        XCTAssertTrue(HabitActions.toggleToday(smoke, in: context))
        XCTAssertEqual(smoke.currentStreak, 5)

        // Atlama bırakma alışkanlığında bir şey yapmaz.
        XCTAssertFalse(HabitActions.toggleSkipToday(smoke, in: context))
        XCTAssertTrue(HabitActions.isDone(smoke))
    }

    func testSlipTwoDaysAgoRestartsTheCount() throws {
        let context = try makeContext()
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let smoke = Habit(name: "Sigara")
        smoke.kind = .quit
        smoke.createdAt = calendar.date(byAdding: .day, value: -9, to: today)!
        context.insert(smoke)
        context.insert(HabitLog(habit: smoke, day: calendar.date(byAdding: .day, value: -2, to: today)!, value: 0, source: .slip))
        try context.save()

        XCTAssertEqual(smoke.currentStreak, 2)
        XCTAssertEqual(StreakCalculator.longestStreak(completedDays: smoke.completedDays), 7)
    }

    func testGroupsFollowDayPartsOnlyWhenUsed() {
        let a = Habit(name: "A"), b = Habit(name: "B"), c = Habit(name: "C")
        XCTAssertEqual(HabitGroup.make([a, b, c]).map(\.id), ["any"])
        b.dayPart = .evening
        c.dayPart = .morning
        let groups = HabitGroup.make([a, b, c])
        XCTAssertEqual(groups.map(\.id), ["morning", "evening", "any"])
        XCTAssertEqual(groups.first?.habits.map(\.name), ["C"])
    }

    func testRoutineLeavesOutDoneSkippedAndQuitHabits() throws {
        let context = try makeContext()
        let done = Habit(name: "Yapıldı"), skipped = Habit(name: "Atlandı"), open = Habit(name: "Açık"), quit = Habit(name: "Bırak")
        quit.kind = .quit
        [done, skipped, open, quit].forEach(context.insert)
        HabitActions.toggleToday(done, in: context)
        HabitActions.toggleSkipToday(skipped, in: context)
        XCTAssertEqual(RoutineRun.pending([done, skipped, open, quit]).map(\.name), ["Açık"])
    }
}
