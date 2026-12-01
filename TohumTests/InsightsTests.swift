import XCTest
@testable import Tohum

final class InsightsTests: XCTestCase {
    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Istanbul")!
        return calendar
    }()

    private func day(_ day: Int, hour: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))!
    }

    func testCompletionCountsOnlyHabitsThatExistedThatDay() {
        let old = InsightMath.HabitDays(createdAt: day(1), completedDays: [day(8), day(9), day(10)])
        let new = InsightMath.HabitDays(createdAt: day(10, hour: 15), completedDays: [day(10)])
        let result = InsightMath.completionByDay(habits: [old, new], days: 3, endingAt: day(10, hour: 20), includeToday: true, calendar: calendar)
        XCTAssertEqual(result, [day(8): 1, day(9): 1, day(10): 1])

        let partly = InsightMath.HabitDays(createdAt: day(1), completedDays: [day(9)])
        let mixed = InsightMath.completionByDay(habits: [old, partly], days: 2, endingAt: day(10), includeToday: false, calendar: calendar)
        XCTAssertEqual(mixed, [day(8): 0.5, day(9): 1])
    }

    func testCompletionSkipsDaysBeforeAnyHabit() {
        let habit = InsightMath.HabitDays(createdAt: day(9), completedDays: [])
        let result = InsightMath.completionByDay(habits: [habit], days: 5, endingAt: day(10), includeToday: true, calendar: calendar)
        XCTAssertEqual(result, [day(9): 0, day(10): 0])
    }

    func testCorrelationNeedsEnoughDaysAndAClearPositiveDifference() {
        var completion: [Date: Double] = [:]
        var sleep: [Date: Double] = [:]
        for index in 1...3 { completion[day(index)] = 0.9; sleep[day(index)] = 7.5 }
        for index in 4...6 { completion[day(index)] = 0.5; sleep[day(index)] = 5.5 }

        let found = InsightMath.correlation(metric: .sleepHours, threshold: 7, completion: completion, values: sleep)
        XCTAssertEqual(found?.daysMet, 3)
        XCTAssertEqual(found?.daysOther, 3)
        XCTAssertEqual(found?.rateMet ?? 0, 0.9, accuracy: 0.001)
        XCTAssertEqual(found?.rateOther ?? 0, 0.5, accuracy: 0.001)

        // Az gün: sonuç yok.
        sleep[day(6)] = nil
        XCTAssertNil(InsightMath.correlation(metric: .sleepHours, threshold: 7, completion: completion, values: sleep))
        sleep[day(6)] = 5.5

        // Fark küçük ya da ters yöndeyse sonuç yok.
        for index in 4...6 { completion[day(index)] = 0.85 }
        XCTAssertNil(InsightMath.correlation(metric: .sleepHours, threshold: 7, completion: completion, values: sleep))
        for index in 4...6 { completion[day(index)] = 1 }
        XCTAssertNil(InsightMath.correlation(metric: .sleepHours, threshold: 7, completion: completion, values: sleep))
    }

    func testWeeklySummary() {
        let read = InsightMath.HabitDays(createdAt: day(1), completedDays: [day(8), day(9), day(10), day(2)])
        let walk = InsightMath.HabitDays(createdAt: day(1), completedDays: [day(9)])
        let summary = InsightMath.weeklySummary(
            habits: [read, walk],
            focusMinutesByDay: [day(9): 25, day(10): 50, day(1): 90],
            sleepHours: [day(9): 7, day(10): 8, day(1): 4],
            steps: [:],
            today: day(10, hour: 21),
            calendar: calendar
        )
        // 4..10 Aralık: işaretler 8 (1), 9 (2), 10 (1) → oranlar 0,5 + 1 + 0,5 = 2 / 7 gün.
        XCTAssertEqual(summary.completionRate ?? 0, 2.0 / 7.0, accuracy: 0.001)
        XCTAssertEqual(summary.marks, 4)
        XCTAssertEqual(summary.bestDay, day(9))
        XCTAssertEqual(summary.focusMinutes, 75)
        XCTAssertEqual(summary.averageSleepHours, 7.5)
        XCTAssertNil(summary.averageSteps)
    }

    func testWeeklySummaryWithoutHabits() {
        let summary = InsightMath.weeklySummary(habits: [], focusMinutesByDay: [:], sleepHours: [:], steps: [:], today: day(10), calendar: calendar)
        XCTAssertNil(summary.completionRate)
        XCTAssertEqual(summary.marks, 0)
        XCTAssertNil(summary.bestDay)
    }

    func testInsightsAreOffByDefault() {
        UserDefaults.standard.removeObject(forKey: HealthInsights.defaultsKey)
        XCTAssertFalse(HealthInsights.isEnabled)
    }
}
