import XCTest
import SwiftData
@testable import Tohum

final class BackupAndYearTests: XCTestCase {
    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Istanbul")!
        calendar.firstWeekday = 2
        return calendar
    }()

    private func day(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day))!
    }

    /// İki alışkanlık, birkaç işaret, bir günlük kaydı ve bir odak oturumu olan veritabanı.
    private func seededContext() throws -> ModelContext {
        let context = ModelContext(try SharedStore.inMemoryContainer())
        let read = Habit(name: "Kitap oku", icon: "book")
        read.dayPartRaw = DayPart.evening.rawValue
        read.reminderHour = 21
        read.reminderMinute = 30
        let water = Habit(name: "Su, \"bol\" iç", icon: "drop")
        water.kind = .count
        water.targetValue = 8
        water.unit = "bardak"
        water.sortOrder = 1
        context.insert(read)
        context.insert(water)
        context.insert(HabitLog(habit: read, day: day(2026, 12, 1)))
        context.insert(HabitLog(habit: read, day: day(2026, 12, 2), source: .skipped))
        context.insert(HabitLog(habit: water, day: day(2026, 12, 1), value: 3, source: .partial))
        JournalActions.save(date: day(2026, 12, 1), mood: .good, text: "İyi bir gün", prompt: "Soru", in: context, calendar: calendar)
        let session = FocusSession(habitID: read.id, startedAt: day(2026, 12, 1), plannedMinutes: 25)
        session.actualMinutes = 20
        session.note = "Sayfa 42"
        context.insert(session)
        try context.save()
        return context
    }

    // MARK: Yedek

    func testBackupRoundTripsThroughJSON() throws {
        let context = try seededContext()
        let file = Backup.make(in: context, now: day(2026, 12, 3))

        XCTAssertEqual(file.version, BackupFile.currentVersion)
        XCTAssertEqual(file.habits.map(\.name), ["Kitap oku", "Su, \"bol\" iç"])
        XCTAssertEqual(file.habits[0].logs.count, 2)
        XCTAssertEqual(file.journal.count, 1)
        XCTAssertEqual(file.focus.first?.note, "Sayfa 42")

        // Dosyada tarihler saniye duyarlığında durur; kayıtların oluşturulma anındaki
        // saniye kesirleri yedeğe girmez. Geri kalan her şey aynen dönmeli.
        let decoded = try Backup.decode(try Backup.encode(file))
        XCTAssertEqual(decoded.habits.map(\.id), file.habits.map(\.id))
        XCTAssertEqual(decoded.habits.map(\.name), file.habits.map(\.name))
        XCTAssertEqual(decoded.habits.map(\.kindRaw), file.habits.map(\.kindRaw))
        XCTAssertEqual(decoded.habits.map(\.targetValue), file.habits.map(\.targetValue))
        XCTAssertEqual(decoded.habits.map { $0.logs.map(\.id) }, file.habits.map { $0.logs.map(\.id) })
        XCTAssertEqual(decoded.habits.map { $0.logs.map(\.day) }, file.habits.map { $0.logs.map(\.day) })
        XCTAssertEqual(decoded.habits.map { $0.logs.map(\.sourceRaw) }, file.habits.map { $0.logs.map(\.sourceRaw) })
        XCTAssertEqual(decoded.habits.map { $0.logs.map(\.value) }, file.habits.map { $0.logs.map(\.value) })
        XCTAssertEqual(decoded.journal, file.journal)
        XCTAssertEqual(decoded.focus, file.focus)
        // Bir kez dosyadan geçtikten sonra yeniden yazıp okumak hiçbir şeyi değiştirmez.
        XCTAssertEqual(try Backup.decode(try Backup.encode(decoded)), decoded)
    }

    func testRestoreIntoEmptyStoreBringsEverythingBack() throws {
        let file = Backup.make(in: try seededContext())
        let fresh = ModelContext(try SharedStore.inMemoryContainer())

        let result = Backup.restore(file, in: fresh, calendar: calendar)
        XCTAssertEqual(result, Backup.RestoreResult(habits: 2, logs: 3, journal: 1, focus: 1))

        let habits = try fresh.fetch(FetchDescriptor<Habit>(sortBy: [SortDescriptor(\.sortOrder)]))
        XCTAssertEqual(habits.map(\.name), ["Kitap oku", "Su, \"bol\" iç"])
        XCTAssertEqual(habits[0].dayPart, .evening)
        XCTAssertNil(habits[0].reminderHour, "Bildirim izni gerektiği için hatırlatma kapalı gelir")
        XCTAssertEqual(habits[1].kind, .count)
        XCTAssertEqual(habits[1].targetValue, 8)
        XCTAssertEqual(habits[0].completedDays, [day(2026, 12, 1)])
        XCTAssertEqual(habits[0].skippedDays, [day(2026, 12, 2)])
        XCTAssertEqual(JournalActions.entry(for: day(2026, 12, 1), in: fresh, calendar: calendar)?.text, "İyi bir gün")
        XCTAssertEqual(FocusSession.totalMinutes(for: habits[0].id, in: fresh), 20)

        // Aynı yedek ikinci kez yüklenirse hiçbir şey çoğalmaz.
        XCTAssertTrue(Backup.restore(file, in: fresh, calendar: calendar).isEmpty)
        XCTAssertEqual(try fresh.fetch(FetchDescriptor<HabitLog>()).count, 3)
    }

    func testRestoreOnlyAddsWhatIsMissing() throws {
        let context = try seededContext()
        let file = Backup.make(in: context)

        // Yedekten sonra bir işaret silinir, bir günlük kaydı değiştirilir.
        let read = try XCTUnwrap(try context.fetch(FetchDescriptor<Habit>()).first { $0.name == "Kitap oku" })
        let removed = try XCTUnwrap(read.logs?.first { $0.day == day(2026, 12, 1) })
        context.delete(removed)
        JournalActions.save(date: day(2026, 12, 1), mood: .great, text: "Sonradan değişti", prompt: "", in: context, calendar: calendar)
        try context.save()

        let result = Backup.restore(file, in: context, calendar: calendar)
        XCTAssertEqual(result, Backup.RestoreResult(habits: 0, logs: 1, journal: 0, focus: 0))
        XCTAssertEqual(JournalActions.entry(for: day(2026, 12, 1), in: context, calendar: calendar)?.text, "Sonradan değişti",
                       "Var olan kayda dokunulmamalı")
    }

    func testDecodingRejectsForeignAndNewerFiles() throws {
        XCTAssertThrowsError(try Backup.decode(Data("{\"merhaba\":1}".utf8))) {
            XCTAssertEqual($0 as? BackupError, .unreadable)
        }
        var file = BackupFile(exportedAt: day(2026, 12, 3))
        file.version = BackupFile.currentVersion + 1
        XCTAssertThrowsError(try Backup.decode(try Backup.encode(file))) {
            XCTAssertEqual($0 as? BackupError, .newerVersion(BackupFile.currentVersion + 1))
        }
    }

    func testCSVListsLogsByDayWithEscaping() throws {
        let csv = Backup.csv(Backup.make(in: try seededContext()), calendar: calendar)
        XCTAssertEqual(csv, """
        date,habit,status,value
        2026-12-01,Kitap oku,done,1
        2026-12-01,"Su, ""bol"" iç",partial,3
        2026-12-02,Kitap oku,skipped,1

        """)
    }

    func testFileName() {
        XCTAssertEqual(Backup.fileName(extension: "json", now: day(2026, 3, 7), calendar: calendar), "Tohum-2026-03-07.json")
    }

    // MARK: Yıl özeti

    func testYearReviewCountsOnlyThatYear() {
        let reading = YearReviewHabit(
            name: "Kitap oku", icon: "book",
            completedDays: [day(2025, 12, 31), day(2026, 1, 1), day(2026, 1, 2), day(2026, 1, 3), day(2026, 3, 10)]
        )
        let running = YearReviewHabit(
            name: "Koşu", icon: "figure.run",
            completedDays: [day(2026, 1, 2), day(2026, 3, 10), day(2026, 3, 11), day(2026, 3, 12), day(2026, 3, 13), day(2026, 3, 14)]
        )
        let review = YearReview.make(
            year: 2026,
            habits: [reading, running],
            focus: [(date: day(2026, 2, 1), minutes: 50), (date: day(2025, 2, 1), minutes: 500)],
            journal: [
                (date: day(2026, 1, 1), mood: "good"), (date: day(2026, 1, 2), mood: "good"),
                (date: day(2026, 1, 3), mood: "bad"), (date: day(2026, 1, 4), mood: ""),
                (date: day(2025, 6, 1), mood: "bad"), (date: day(2025, 6, 2), mood: "bad"),
            ],
            calendar: calendar
        )

        XCTAssertEqual(review.totalCompletions, 10)
        XCTAssertEqual(review.activeDays, 8)
        XCTAssertEqual(review.bestStreak, 5)
        XCTAssertEqual(review.bestStreakHabit, "Koşu")
        XCTAssertEqual(review.topHabit, "Koşu")
        XCTAssertEqual(review.topHabitDays, 6)
        XCTAssertEqual(review.topHabitIcon, "figure.run")
        XCTAssertEqual(review.monthly[0], 4)
        XCTAssertEqual(review.monthly[2], 6)
        XCTAssertEqual(review.bestMonth, 3)
        XCTAssertEqual(review.focusMinutes, 50)
        XCTAssertEqual(review.journalEntries, 4)
        XCTAssertEqual(review.topMood, .good)
        XCTAssertFalse(review.isEmpty)
    }

    func testEmptyYear() {
        let review = YearReview.make(year: 2030, habits: [YearReviewHabit(name: "Kitap", completedDays: [day(2026, 1, 1)])],
                                     focus: [], journal: [], calendar: calendar)
        XCTAssertTrue(review.isEmpty)
        XCTAssertNil(review.bestMonth)
        XCTAssertNil(review.topMood)
        XCTAssertNil(review.topHabit)
    }

    func testYearsWithDataNewestFirst() {
        let years = YearReview.years(dates: [day(2024, 5, 1), day(2026, 1, 1), day(2024, 7, 1)], now: day(2027, 1, 5), calendar: calendar)
        XCTAssertEqual(years, [2027, 2026, 2024])
    }

    // MARK: Şablonlar

    func testTemplatesAreUniqueAndUsable() {
        let templates = HabitTemplate.all
        XCTAssertEqual(Set(templates.map(\.id)).count, templates.count)
        XCTAssertTrue(templates.allSatisfy { !$0.name.isEmpty })
        let water = templates.first { $0.id == "water" }
        XCTAssertEqual(water?.kind, .check)
        XCTAssertEqual(water?.isWater, true)
        XCTAssertEqual(water?.countTarget, 2)
        XCTAssertEqual(templates.first { $0.id == "sugar" }?.kind, .quit)
    }
}
