import XCTest
@testable import Tohum

final class SpeechAndMemoriesTests: XCTestCase {
    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Istanbul")!
        return calendar
    }()

    private func day(_ year: Int, _ month: Int, _ day: Int, hour: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    // MARK: Konuşmadan yazıya

    func testAppendToEmptyAndExistingText() {
        XCTAssertEqual(SpeechText.append("  Merhaba. ", to: ""), "Merhaba.")
        XCTAssertEqual(SpeechText.append("İkinci cümle.", to: "İlk cümle.\n"), "İlk cümle.\nİkinci cümle.")
        XCTAssertEqual(SpeechText.append("   ", to: "Aynı kalır."), "Aynı kalır.")
    }

    func testRecognitionLocaleFollowsAppLanguage() {
        XCTAssertEqual(SpeechText.localeIdentifier(preferredLanguages: ["tr"]), "tr-TR")
        XCTAssertEqual(SpeechText.localeIdentifier(preferredLanguages: ["en"]), "en-US")
        XCTAssertEqual(SpeechText.localeIdentifier(preferredLanguages: []), "tr-TR")
    }

    // MARK: Geçmişte bugün

    func testCandidatesCoverMonthsAndYears() {
        let candidates = JournalMemories.candidates(today: day(2026, 12, 2, hour: 15), calendar: calendar)
        XCTAssertEqual(candidates.count, 3 + JournalMemories.maxYears)
        XCTAssertEqual(candidates[0], .init(date: day(2026, 11, 2), distance: .months(1)))
        XCTAssertEqual(candidates[2], .init(date: day(2026, 6, 2), distance: .months(6)))
        XCTAssertEqual(candidates[3], .init(date: day(2025, 12, 2), distance: .years(1)))
    }

    func testFindReturnsOnlyWrittenDays() {
        let written: Set<Date> = [day(2026, 11, 2), day(2025, 12, 2), day(2026, 11, 3)]
        let found = JournalMemories.find(writtenDays: written, today: day(2026, 12, 2), calendar: calendar)
        XCTAssertEqual(found.map(\.distance), [.months(1), .years(1)])
        XCTAssertTrue(JournalMemories.find(writtenDays: [], today: day(2026, 12, 2), calendar: calendar).isEmpty)
    }

    func testMonthEndFallsBackToLastDay() {
        // 31 Mart'tan bir ay önce 28 Şubat'tır (2026 artık yıl değil).
        let candidates = JournalMemories.candidates(today: day(2026, 3, 31), calendar: calendar)
        XCTAssertEqual(candidates[0].date, day(2026, 2, 28))
    }

    // MARK: AI alışkanlık önerisi

    func testSuggestionMessageListsOnlyNames() {
        XCTAssertEqual(HabitSuggestionPrompt.message(existing: []), "Kullanıcının henüz alışkanlığı yok.")
        XCTAssertEqual(
            HabitSuggestionPrompt.message(existing: ["Su iç", "Kitap oku"]),
            "Kullanıcının alışkanlıkları:\n- Su iç\n- Kitap oku"
        )
    }

    func testParseStripsNumberingAndDuplicates() {
        let response = """
        1. Esneme yap
        - Kitap oku
        2) "Erken kalk."
        • esneme yap

        10 dakika yürü
        """
        XCTAssertEqual(
            HabitSuggestionPrompt.parse(response, existing: ["kitap oku"]),
            ["Esneme yap", "Erken kalk", "10 dakika yürü"]
        )
    }

    func testParseLimitsCountAndLength() {
        let long = String(repeating: "a", count: 41)
        let response = (["\(long)"] + (1...8).map { "Öneri \($0)" }).joined(separator: "\n")
        let parsed = HabitSuggestionPrompt.parse(response)
        XCTAssertEqual(parsed.count, 5)
        XCTAssertEqual(parsed.first, "Öneri 1")
    }

    func testStubCommenterAnswersSuggestionPrompt() async throws {
        let response = try await StubCommenter().respond(instructions: HabitSuggestionPrompt.instructions, message: "")
        XCTAssertEqual(HabitSuggestionPrompt.parse(response, existing: ["Kitap oku"]), ["Esneme yap", "Erken kalk"])
    }
}
