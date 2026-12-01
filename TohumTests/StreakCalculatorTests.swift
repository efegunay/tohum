import XCTest
@testable import Tohum

final class StreakCalculatorTests: XCTestCase {
    private var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Istanbul")!
        return c
    }()

    private func day(_ offset: Int, from today: Date) -> Date {
        calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: today))!
    }

    func testStreakCountsBackFromToday() {
        let today = Date()
        let days: Set<Date> = [day(0, from: today), day(-1, from: today), day(-2, from: today)]
        XCTAssertEqual(StreakCalculator.currentStreak(completedDays: days, today: today, calendar: calendar), 3)
    }

    func testStreakSurvivesUntilTodayIsOver() {
        let today = Date()
        let days: Set<Date> = [day(-1, from: today), day(-2, from: today)]
        XCTAssertEqual(StreakCalculator.currentStreak(completedDays: days, today: today, calendar: calendar), 2)
    }

    func testStreakBreaksAfterMissedDay() {
        let today = Date()
        let days: Set<Date> = [day(-2, from: today), day(-3, from: today)]
        XCTAssertEqual(StreakCalculator.currentStreak(completedDays: days, today: today, calendar: calendar), 0)
    }

    func testLongestStreak() {
        let today = Date()
        let days: Set<Date> = [day(-10, from: today), day(-9, from: today), day(-8, from: today), day(-5, from: today), day(-4, from: today)]
        XCTAssertEqual(StreakCalculator.longestStreak(completedDays: days, calendar: calendar), 3)
    }

    func testLastSevenDaysIsOldestFirst() {
        let today = Date()
        let flags = StreakCalculator.lastSevenDays(completedDays: [day(0, from: today), day(-6, from: today)], today: today, calendar: calendar)
        XCTAssertEqual(flags, [true, false, false, false, false, false, true])
    }
}
