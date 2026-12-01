import XCTest
@testable import Tohum

final class HabitStatsTests: XCTestCase {
    private let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Istanbul")!
        return c
    }()

    private let today = Date()

    private func day(_ offset: Int) -> Date {
        calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: today))!
    }

    func testRateUsesThirtyDayWindowForOldHabit() {
        let days = Set((0..<15).map { day(-$0) })
        let stats = HabitStats(completedDays: days, createdAt: day(-200), today: today, calendar: calendar)
        XCTAssertEqual(stats.completionRate, 0.5, accuracy: 0.0001)
        XCTAssertEqual(stats.currentStreak, 15)
        XCTAssertEqual(stats.totalDays, 15)
    }

    func testRateOnlyCountsDaysSinceCreation() {
        // 4 gün önce oluşturuldu (bugün dahil 5 gün), 4 günü tamamlandı.
        let days: Set<Date> = [day(0), day(-1), day(-2), day(-4)]
        let stats = HabitStats(completedDays: days, createdAt: day(-4), today: today, calendar: calendar)
        XCTAssertEqual(stats.completionRate, 0.8, accuracy: 0.0001)
        XCTAssertEqual(stats.longestStreak, 3)
    }

    func testNewHabitWithNoLogsIsZeroNotNaN() {
        let stats = HabitStats(completedDays: [], createdAt: today, today: today, calendar: calendar)
        XCTAssertEqual(stats.completionRate, 0)
        XCTAssertEqual(stats.currentStreak, 0)
    }

    func testRecentDaysGridIsOldestFirst() {
        let stats = HabitStats(completedDays: [day(0), day(-34)], createdAt: day(-100), today: today, calendar: calendar)
        XCTAssertEqual(stats.recentDays.count, 35)
        XCTAssertTrue(stats.recentDays.first!)
        XCTAssertTrue(stats.recentDays.last!)
        XCTAssertEqual(stats.recentDays.filter { $0 }.count, 2)
    }
}
