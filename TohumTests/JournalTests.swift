import XCTest
import SwiftData
@testable import Tohum

final class JournalTests: XCTestCase {
    func testPromptIsStableWithinADayAndRotates() {
        let calendar = Calendar.current
        let morning = calendar.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 8))!
        let evening = calendar.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 22))!
        let nextDay = calendar.date(from: DateComponents(year: 2026, month: 12, day: 2, hour: 8))!
        let count = JournalPrompts.all.count

        XCTAssertGreaterThan(count, 1)
        XCTAssertEqual(JournalPrompts.index(for: morning, count: count), JournalPrompts.index(for: evening, count: count))
        XCTAssertNotEqual(JournalPrompts.index(for: morning, count: count), JournalPrompts.index(for: nextDay, count: count))
        XCTAssertEqual(JournalPrompts.index(for: morning, count: 0), 0)
        XCTAssertFalse(JournalPrompts.prompt(for: morning).isEmpty)
    }

    func testSaveCreatesOneEntryPerDayAndUpdatesIt() throws {
        let context = ModelContext(try SharedStore.inMemoryContainer())
        let now = Date()

        JournalActions.save(date: now, mood: .good, text: "  İlk yazı \n", prompt: "Soru", in: context)
        JournalActions.save(date: now, mood: .great, text: "İkinci yazı", prompt: "Başka soru", in: context)

        let all = try context.fetch(FetchDescriptor<JournalEntry>())
        XCTAssertEqual(all.count, 1)
        let entry = try XCTUnwrap(JournalActions.entry(for: now, in: context))
        XCTAssertEqual(entry.text, "İkinci yazı")
        XCTAssertEqual(entry.mood, JournalMood.great.rawValue)
        XCTAssertEqual(entry.prompt, "Soru")
        XCTAssertEqual(entry.date, Calendar.current.startOfDay(for: now))
    }

    func testEntryLookupIsPerDay() throws {
        let context = ModelContext(try SharedStore.inMemoryContainer())
        let today = Date()
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: today)!
        JournalActions.save(date: yesterday, mood: nil, text: "Dün", prompt: "", in: context)

        XCTAssertNil(JournalActions.entry(for: today, in: context))
        XCTAssertEqual(JournalActions.entry(for: yesterday, in: context)?.text, "Dün")
    }

    func testSavingEmptyRemovesEntry() throws {
        let context = ModelContext(try SharedStore.inMemoryContainer())
        let now = Date()
        XCTAssertNil(JournalActions.save(date: now, mood: nil, text: "   ", prompt: "", in: context))
        JournalActions.save(date: now, mood: .okay, text: "", prompt: "", in: context)
        XCTAssertNotNil(JournalActions.entry(for: now, in: context))

        JournalActions.save(date: now, mood: nil, text: "", prompt: "", in: context)
        XCTAssertNil(JournalActions.entry(for: now, in: context))
    }
}
