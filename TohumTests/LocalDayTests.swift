import XCTest
import SwiftData
@testable import Tohum

final class LocalDayTests: XCTestCase {
    private func calendar(_ id: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: id)!
        return calendar
    }

    private func midnight(_ y: Int, _ m: Int, _ d: Int, in calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d))!
    }

    func testLocalMidnightIsUnchanged() {
        let istanbul = calendar("Europe/Istanbul")
        let day = midnight(2026, 11, 20, in: istanbul)
        XCTAssertEqual(LocalDay.normalize(day, calendar: istanbul), day)
    }

    func testMidnightFromEasternZoneKeepsCalendarDayInWesternZone() {
        // İstanbul'da işaretlenen 20 Kasım, New York'a gidince 19 Kasım'a kaymamalı.
        let stored = midnight(2026, 11, 20, in: calendar("Europe/Istanbul"))
        let newYork = calendar("America/New_York")
        XCTAssertEqual(LocalDay.normalize(stored, calendar: newYork), midnight(2026, 11, 20, in: newYork))
    }

    func testMidnightFromWesternZoneKeepsCalendarDayInEasternZone() {
        let stored = midnight(2026, 11, 20, in: calendar("America/Los_Angeles"))
        let tokyo = calendar("Asia/Tokyo")
        XCTAssertEqual(LocalDay.normalize(stored, calendar: tokyo), midnight(2026, 11, 20, in: tokyo))
    }

    func testConsecutiveDaysStayDistinctAfterTravel() {
        let istanbul = calendar("Europe/Istanbul")
        let london = calendar("Europe/London")
        let days = (18...20).map { midnight(2026, 11, $0, in: istanbul) }
        let normalized = days.map { LocalDay.normalize($0, calendar: london) }
        XCTAssertEqual(normalized, (18...20).map { midnight(2026, 11, $0, in: london) })
    }

    func testLogFromAnotherTimeZoneCountsForTodayAndNotYesterday() throws {
        let context = ModelContext(try SharedStore.inMemoryContainer())
        let habit = Habit(name: "Kitap oku")
        context.insert(habit)
        let here = Calendar.current
        let today = here.startOfDay(for: Date())
        let parts = here.dateComponents([.year, .month, .day], from: today)
        let otherID = TimeZone.current.secondsFromGMT() == -36_000 ? "Asia/Tokyo" : "Pacific/Honolulu"
        let storedElsewhere = calendar(otherID).date(from: parts)!
        let log = HabitLog(habit: habit, day: today)
        log.day = storedElsewhere
        context.insert(log)
        try context.save()

        XCTAssertTrue(HabitActions.isDone(habit))
        XCTAssertFalse(HabitActions.isDone(habit, on: here.date(byAdding: .day, value: -1, to: today)!))
        XCTAssertEqual(habit.completedDays, [today])
    }

    func testDayNumberMatchesCalendarAcrossZonesAndDST() {
        // São Paulo'da 2018'de yaz saati gece yarısı başlıyordu: o gün 01:00'de başlar.
        for id in ["Europe/Istanbul", "America/New_York", "America/Sao_Paulo", "Australia/Lord_Howe", "Pacific/Kiritimati"] {
            let cal = calendar(id)
            var day = midnight(2018, 1, 1, in: cal)
            for _ in 0..<800 {
                let number = DayNumber.number(of: day, in: cal.timeZone)
                XCTAssertEqual(DayNumber.start(of: number, calendar: cal), day, id)
                XCTAssertEqual(DayNumber.weekday(of: number), cal.component(.weekday, from: day), id)
                XCTAssertEqual(DayNumber.number(of: day.addingTimeInterval(80_000), in: cal.timeZone), number, id)
                day = cal.startOfDay(for: cal.date(byAdding: .hour, value: 30, to: day)!)
            }
        }
    }

    func testStreakPerformanceWithThreeYearsOfHistory() {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let days = Set((0..<1095).map { cal.date(byAdding: .day, value: -$0, to: today)! })
        measure {
            for _ in 0..<200 {
                _ = StreakCalculator.currentStreak(completedDays: days, schedule: .days(weekdays: [2, 4, 6]))
                _ = StreakCalculator.longestStreak(completedDays: days, schedule: .days(weekdays: [2, 4, 6]))
            }
        }
    }
}

