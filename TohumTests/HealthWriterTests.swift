import XCTest
@testable import Tohum

final class HealthWriterTests: XCTestCase {
    func testMindfulIntervalCoversWorkedMinutesEndingAtFinish() {
        let end = Date(timeIntervalSince1970: 1_800_000_000)
        let interval = HealthWriter.mindfulInterval(endedAt: end, actualMinutes: 25)
        XCTAssertEqual(interval?.end, end)
        XCTAssertEqual(interval?.duration, 25 * 60)
        XCTAssertNil(HealthWriter.mindfulInterval(endedAt: end, actualMinutes: 0))
    }

    func testValenceIsOrderedAndWithinHealthRange() {
        let values = JournalMood.allCases.map(HealthWriter.valence(for:))
        XCTAssertEqual(values, values.sorted(by: >))
        XCTAssertEqual(values.first, 1)
        XCTAssertEqual(values.last, -1)
        XCTAssertEqual(HealthWriter.valence(for: .okay), 0)
    }

    func testMoodDateIsNowForTodayAndNoonForPastDays() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Istanbul")!
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 2, hour: 21, minute: 15))!
        let today = calendar.startOfDay(for: now)
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today)!
        XCTAssertEqual(HealthWriter.moodDate(forDay: today, now: now, calendar: calendar), now)
        XCTAssertEqual(
            HealthWriter.moodDate(forDay: yesterday, now: now, calendar: calendar),
            calendar.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 12))
        )
    }

    func testWritingIsOffByDefaultAndNeverTouchesHealthInTests() {
        XCTAssertFalse(HealthWriter.isAvailable)
    }
}
