import XCTest
import SwiftData
@testable import Tohum

final class JournalExtrasTests: XCTestCase {
    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Istanbul")!
        calendar.firstWeekday = 2
        calendar.locale = Locale(identifier: "tr_TR")
        return calendar
    }()

    private func day(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day))!
    }

    // MARK: Arama

    func testSearchIgnoresCaseAndTurkishDiacritics() {
        XCTAssertTrue(JournalSearch.matches(text: "Bugün IŞIK çok güzeldi", query: "isik"))
        XCTAssertTrue(JournalSearch.matches(text: "Yürüyüşe çıktım", query: "YURUYUSE"))
        XCTAssertTrue(JournalSearch.matches(text: "İstanbul'da yağmur", query: "istanbul yagmur"))
        XCTAssertFalse(JournalSearch.matches(text: "Yürüyüşe çıktım", query: "koşu"))
    }

    func testSearchNeedsEveryWordAndLooksAtPromptAndComment() {
        XCTAssertTrue(JournalSearch.matches(text: "Kitap okudum", prompt: "Bugün neyi iyi yaptın?", query: "kitap iyi"))
        XCTAssertTrue(JournalSearch.matches(text: "", comment: "Yürüyüş sana iyi gelmiş", query: "yürüyüş"))
        XCTAssertFalse(JournalSearch.matches(text: "Kitap okudum", query: "kitap spor"))
        XCTAssertTrue(JournalSearch.matches(text: "Her şey", query: "   "))
    }

    func testFilterKeepsOrder() throws {
        let context = ModelContext(try SharedStore.inMemoryContainer())
        JournalActions.save(date: day(2026, 12, 1), mood: nil, text: "Sabah koşusu", prompt: "", in: context, calendar: calendar)
        JournalActions.save(date: day(2026, 12, 2), mood: nil, text: "Kitap", prompt: "", in: context, calendar: calendar)
        JournalActions.save(date: day(2026, 12, 3), mood: nil, text: "Akşam koşusu", prompt: "", in: context, calendar: calendar)
        let entries = try context.fetch(FetchDescriptor<JournalEntry>(sortBy: [SortDescriptor(\.date)]))
        XCTAssertEqual(JournalSearch.filter(entries, query: "kosu").map(\.text), ["Sabah koşusu", "Akşam koşusu"])
    }

    // MARK: Ruh hali takvimi

    func testGridAlignsToFirstWeekday() {
        // 1 Aralık 2026 salı; hafta pazartesi başlıyorsa önünde bir boşluk olur.
        let grid = MoodCalendar.grid(for: day(2026, 12, 15), calendar: calendar)
        XCTAssertEqual(grid.count % 7, 0)
        XCTAssertNil(grid[0])
        XCTAssertEqual(grid[1], day(2026, 12, 1))
        XCTAssertEqual(grid.compactMap { $0 }.count, 31)
        XCTAssertEqual(grid.compactMap { $0 }.last, day(2026, 12, 31))

        var sundayFirst = calendar
        sundayFirst.firstWeekday = 1
        let other = MoodCalendar.grid(for: day(2026, 12, 15), calendar: sundayFirst)
        XCTAssertEqual(other.firstIndex(of: day(2026, 12, 1)), 2)
    }

    func testFebruaryStartingOnMondayHasNoPadding() {
        // 1 Şubat 2027 pazartesi, 28 gün: tam dört hafta.
        let grid = MoodCalendar.grid(for: day(2027, 2, 10), calendar: calendar)
        XCTAssertEqual(grid.count, 28)
        XCTAssertFalse(grid.contains(nil))
    }

    func testWeekdaySymbolsStartAtFirstWeekday() {
        let symbols = MoodCalendar.weekdaySymbols(calendar: calendar)
        XCTAssertEqual(symbols.count, 7)
        XCTAssertEqual(symbols.first, calendar.veryShortStandaloneWeekdaySymbols[1])
        XCTAssertEqual(symbols.last, calendar.veryShortStandaloneWeekdaySymbols[0])
    }

    func testMoodsAndMonthlyCounts() {
        let moods = MoodCalendar.moods(from: [
            (date: day(2026, 12, 1).addingTimeInterval(9 * 3600), mood: "good"),
            (date: day(2026, 12, 2), mood: "good"),
            (date: day(2026, 12, 3), mood: "bad"),
            (date: day(2026, 12, 4), mood: ""),
            (date: day(2026, 11, 30), mood: "great"),
        ], calendar: calendar)

        XCTAssertEqual(moods[day(2026, 12, 1)], .good)
        XCTAssertNil(moods[day(2026, 12, 4)])

        let counts = MoodCalendar.counts(in: day(2026, 12, 10), moods: moods, calendar: calendar)
        XCTAssertEqual(counts.map(\.mood), [.good, .bad])
        XCTAssertEqual(counts.map(\.count), [2, 1])
        XCTAssertTrue(MoodCalendar.counts(in: day(2026, 10, 1), moods: moods, calendar: calendar).isEmpty)
    }

    // MARK: Haftalık özet

    func testWeeklyMessageListsHabitsAndDaysInOrder() {
        let message = WeeklySummaryPrompt.message(
            days: [
                WeeklySummaryDay(date: day(2026, 12, 3), moodLabel: "İyi", text: "Yürüyüş iyi geldi."),
                WeeklySummaryDay(date: day(2026, 12, 1), moodLabel: nil, text: ""),
            ],
            habits: [
                WeeklySummaryHabit(name: "Kitap oku", doneDays: 5),
                WeeklySummaryHabit(name: "Şeker", doneDays: 6, isQuit: true),
            ],
            calendar: calendar
        )

        XCTAssertTrue(message.contains("- Kitap oku: 7 günün 5 gününde yapıldı"))
        XCTAssertTrue(message.contains("- Şeker: bırakmaya çalışıyor, 7 günün 6 gününde uzak durdu"))
        XCTAssertTrue(message.contains("3 Aralık Perşembe (ruh hali: İyi):\nYürüyüş iyi geldi."))
        XCTAssertTrue(message.contains("(Yazı yok, yalnızca ruh hali işaretlendi.)"))
        let first = try? XCTUnwrap(message.range(of: "1 Aralık"))
        let second = try? XCTUnwrap(message.range(of: "3 Aralık"))
        if let first, let second {
            XCTAssertLessThan(first.lowerBound, second.lowerBound, "Günler eskiden yeniye sıralanmalı")
        }
    }

    func testWeeklyMessageSaysWhenThereIsNoData() {
        let message = WeeklySummaryPrompt.message(days: [], habits: [], calendar: calendar)
        XCTAssertTrue(message.contains("(Alışkanlık yok.)"))
        XCTAssertTrue(message.contains("(Bu hafta günlük yazılmadı.)"))
    }

    func testWindowIsTodayAndSixDaysBack() {
        let now = day(2026, 12, 3).addingTimeInterval(15 * 3600)
        let window = WeeklySummaryPrompt.window(now: now, calendar: calendar)
        XCTAssertEqual(window.count, 7)
        XCTAssertEqual(window.first, day(2026, 12, 3))
        XCTAssertEqual(window.last, day(2026, 11, 27))
    }

    func testWeeklySummaryIsStoredPerWeek() {
        let name = "weekly-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }

        XCTAssertNil(WeeklySummaryStore.summary(for: day(2026, 12, 2), calendar: calendar, in: defaults))
        WeeklySummaryStore.save("İlk hafta", for: day(2026, 12, 2), calendar: calendar, in: defaults)
        WeeklySummaryStore.save("Yenilendi", for: day(2026, 12, 4), calendar: calendar, in: defaults)
        WeeklySummaryStore.save("Sonraki hafta", for: day(2026, 12, 8), calendar: calendar, in: defaults)

        XCTAssertEqual(WeeklySummaryStore.summary(for: day(2026, 12, 3), calendar: calendar, in: defaults)?.text, "Yenilendi")
        XCTAssertEqual(WeeklySummaryStore.summary(for: day(2026, 12, 9), calendar: calendar, in: defaults)?.text, "Sonraki hafta")
        XCTAssertEqual(WeeklySummaryStore.all(in: defaults).count, 2)
    }

    func testStubAnswersWeeklySummary() async throws {
        let text = try await StubCommenter().respond(
            instructions: WeeklySummaryPrompt.instructions,
            message: WeeklySummaryPrompt.message(days: [], habits: [], calendar: calendar)
        )
        XCTAssertTrue(text.hasPrefix("Test özeti"))
    }

    // MARK: Fotoğraf ve ses notları

    func testAttachmentsBelongToTheirDayInOrder() throws {
        let context = ModelContext(try SharedStore.inMemoryContainer())
        let today = day(2026, 12, 2)
        JournalActions.addAttachment(.audio, data: Data([2]), duration: 12, date: today.addingTimeInterval(3600),
                                     createdAt: today.addingTimeInterval(200), in: context, calendar: calendar)
        JournalActions.addAttachment(.photo, data: Data([1]), date: today,
                                     createdAt: today.addingTimeInterval(100), in: context, calendar: calendar)
        JournalActions.addAttachment(.photo, data: Data([3]), date: day(2026, 12, 1), in: context, calendar: calendar)
        try context.save()

        let found = JournalActions.attachments(for: today.addingTimeInterval(7200), in: context, calendar: calendar)
        XCTAssertEqual(found.map(\.kind), [.photo, .audio])
        XCTAssertEqual(found.last?.duration, 12)
        XCTAssertEqual(found.first?.day, today)
    }

    func testEntryWithOnlyAttachmentIsKept() throws {
        let context = ModelContext(try SharedStore.inMemoryContainer())
        let today = day(2026, 12, 2)
        JournalActions.addAttachment(.photo, data: Data([1]), date: today, in: context, calendar: calendar)

        let entry = JournalActions.save(date: today, mood: nil, text: "", prompt: "Soru", keepEmpty: true, in: context, calendar: calendar)
        XCTAssertNotNil(entry)
        XCTAssertEqual(JournalActions.attachments(for: today, in: context, calendar: calendar).count, 1)

        // Ekler de kaldırılıp boş kaydedilirse kayıt ve artık ekler silinir.
        XCTAssertNil(JournalActions.save(date: today, mood: nil, text: "", prompt: "", in: context, calendar: calendar))
        XCTAssertNil(JournalActions.entry(for: today, in: context, calendar: calendar))
        XCTAssertTrue(JournalActions.attachments(for: today, in: context, calendar: calendar).isEmpty)
    }

    func testDeletingEntryRemovesItsAttachmentsOnly() throws {
        let context = ModelContext(try SharedStore.inMemoryContainer())
        let first = day(2026, 12, 1), second = day(2026, 12, 2)
        let entry = try XCTUnwrap(JournalActions.save(date: first, mood: .good, text: "Bir", prompt: "", in: context, calendar: calendar))
        JournalActions.save(date: second, mood: .good, text: "İki", prompt: "", in: context, calendar: calendar)
        JournalActions.addAttachment(.photo, data: Data([1]), date: first, in: context, calendar: calendar)
        JournalActions.addAttachment(.audio, data: Data([2]), duration: 3, date: second, in: context, calendar: calendar)

        JournalActions.delete(entry, in: context, calendar: calendar)

        XCTAssertTrue(JournalActions.attachments(for: first, in: context, calendar: calendar).isEmpty)
        XCTAssertEqual(JournalActions.attachments(for: second, in: context, calendar: calendar).count, 1)
        XCTAssertEqual(try context.fetch(FetchDescriptor<JournalEntry>()).count, 1)
    }

    func testPhotoIsScaledDownButNeverUp() {
        XCTAssertEqual(JournalPhoto.targetSize(for: CGSize(width: 4000, height: 3000)), CGSize(width: 1600, height: 1200))
        XCTAssertEqual(JournalPhoto.targetSize(for: CGSize(width: 1200, height: 3200)), CGSize(width: 600, height: 1600))
        XCTAssertEqual(JournalPhoto.targetSize(for: CGSize(width: 800, height: 600)), CGSize(width: 800, height: 600))
    }

    func testPreparedPhotoIsJPEGWithinLimit() throws {
        let big = UIGraphicsImageRenderer(size: CGSize(width: 2400, height: 1200)).image { context in
            UIColor.systemGreen.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 2400, height: 1200))
        }
        let data = try XCTUnwrap(JournalPhoto.prepared(try XCTUnwrap(big.pngData())))
        let image = try XCTUnwrap(UIImage(data: data))
        XCTAssertLessThanOrEqual(max(image.size.width, image.size.height) * image.scale, 1600)
        XCTAssertNil(JournalPhoto.prepared(Data("resim değil".utf8)))
    }

    func testVoiceNoteDurationFormat() {
        XCTAssertEqual(VoiceNoteFormat.duration(0), "0:00")
        XCTAssertEqual(VoiceNoteFormat.duration(7.4), "0:07")
        XCTAssertEqual(VoiceNoteFormat.duration(125), "2:05")
    }
}
