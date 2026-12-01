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

    // MARK: Atlanan günler, belirli günler, haftalık hedef

    /// 2026-12-09 Çarşamba.
    private var wednesday: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 9, hour: 12))!
    }

    func testSkippedDayDoesNotBreakOrExtendStreak() {
        let today = wednesday
        let done: Set<Date> = [day(0, from: today), day(-1, from: today), day(-3, from: today)]
        XCTAssertEqual(StreakCalculator.currentStreak(completedDays: done, today: today, calendar: calendar), 2)
        let skipped: Set<Date> = [day(-2, from: today)]
        XCTAssertEqual(StreakCalculator.currentStreak(completedDays: done, skippedDays: skipped, today: today, calendar: calendar), 3)
        XCTAssertEqual(StreakCalculator.longestStreak(completedDays: done, skippedDays: skipped, calendar: calendar), 3)
    }

    func testSkippingTodayKeepsStreakAlive() {
        let today = wednesday
        let done: Set<Date> = [day(-1, from: today), day(-2, from: today)]
        let streak = StreakCalculator.currentStreak(completedDays: done, skippedDays: [day(0, from: today)], today: today, calendar: calendar)
        XCTAssertEqual(streak, 2)
    }

    func testUnscheduledDaysAreNeutral() {
        // Pazartesi (2), Çarşamba (4), Cuma (6).
        let schedule = HabitSchedule.days(weekdays: [2, 4, 6])
        let today = wednesday
        // Çarşamba, Pazartesi ve önceki Cuma yapıldı; aradaki günler planlı değil.
        let done: Set<Date> = [day(0, from: today), day(-2, from: today), day(-5, from: today)]
        XCTAssertEqual(StreakCalculator.currentStreak(completedDays: done, schedule: schedule, today: today, calendar: calendar), 3)
        XCTAssertEqual(StreakCalculator.longestStreak(completedDays: done, schedule: schedule, calendar: calendar), 3)
        // Pazartesi kaçtıysa seri orada biter.
        let missed: Set<Date> = [day(0, from: today), day(-5, from: today)]
        XCTAssertEqual(StreakCalculator.currentStreak(completedDays: missed, schedule: schedule, today: today, calendar: calendar), 1)
    }

    func testWeeklyGoalCountsWeeks() {
        var weekCalendar = calendar
        weekCalendar.firstWeekday = 2 // Pazartesi
        let schedule = HabitSchedule.weekly(times: 2)
        let today = wednesday // haftası 7 Aralık Pazartesi başlar
        func date(_ dayOfMonth: Int, month: Int = 12) -> Date {
            weekCalendar.date(from: DateComponents(year: 2026, month: month, day: dayOfMonth))!
        }
        // Bu hafta 1 (henüz dolmadı), geçen hafta 2, ondan önceki hafta 3, daha önceki hafta 1.
        let done: Set<Date> = [date(8), date(1), date(3), date(23, month: 11), date(24, month: 11), date(28, month: 11), date(17, month: 11)]
        XCTAssertEqual(StreakCalculator.currentStreak(completedDays: done, schedule: schedule, today: today, calendar: weekCalendar), 2)
        XCTAssertEqual(StreakCalculator.longestStreak(completedDays: done, schedule: schedule, calendar: weekCalendar), 2)
        // Bu hafta da dolunca üç olur.
        let filled = done.union([date(9)])
        XCTAssertEqual(StreakCalculator.currentStreak(completedDays: filled, schedule: schedule, today: today, calendar: weekCalendar), 3)
        // Eksik kalan haftada bir gün atlandıysa o hafta bağışlanır.
        let forgiven = StreakCalculator.currentStreak(completedDays: filled, skippedDays: [date(18, month: 11)], schedule: schedule, today: today, calendar: weekCalendar)
        XCTAssertEqual(forgiven, 3)
    }

    func testWeekdayMaskRoundTrip() {
        XCTAssertEqual(HabitSchedule.mask(for: []), 0)
        XCTAssertEqual(HabitSchedule.mask(for: Set(1...7)), 0)
        let mask = HabitSchedule.mask(for: [2, 4, 6])
        XCTAssertEqual(HabitSchedule.weekdays(fromMask: mask), [2, 4, 6])
        XCTAssertTrue(HabitSchedule.days(weekdays: [4]).isScheduled(on: wednesday, calendar: calendar))
        XCTAssertFalse(HabitSchedule.days(weekdays: [5]).isScheduled(on: wednesday, calendar: calendar))
        XCTAssertTrue(HabitSchedule.everyDay.isScheduled(on: wednesday, calendar: calendar))
    }
}
