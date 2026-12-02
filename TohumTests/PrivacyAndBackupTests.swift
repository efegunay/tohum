import XCTest
@testable import Tohum

final class PrivacyAndBackupTests: XCTestCase {
    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Istanbul")!
        return calendar
    }()

    private func day(_ day: Int, hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))!
    }

    // MARK: Otomatik yedek

    func testBackupIsDueAfterSevenDaysOrWhenNeverRun() {
        XCTAssertTrue(AutoBackup.isDue(last: nil, now: day(10), calendar: calendar))
        XCTAssertFalse(AutoBackup.isDue(last: day(4, hour: 23), now: day(10, hour: 8), calendar: calendar))
        XCTAssertTrue(AutoBackup.isDue(last: day(3, hour: 23), now: day(10, hour: 8), calendar: calendar))
    }

    func testBackupFileNameCarriesDate() {
        XCTAssertEqual(AutoBackup.fileName(now: day(2), calendar: calendar), "Tohum-otomatik-2026-12-02.json")
    }

    func testStaleKeepsNewestFourAndIgnoresOtherFiles() {
        let names = [
            "Tohum-otomatik-2026-11-01.json", "Tohum-otomatik-2026-11-08.json", "Tohum-otomatik-2026-11-15.json",
            "Tohum-otomatik-2026-11-22.json", "Tohum-otomatik-2026-11-29.json", "Tohum-otomatik-2026-12-06.json",
            "Tohum-2026-10-01.json", "notlar.txt",
        ]
        XCTAssertEqual(
            AutoBackup.stale(names: names),
            ["Tohum-otomatik-2026-11-08.json", "Tohum-otomatik-2026-11-01.json"]
        )
        XCTAssertTrue(AutoBackup.stale(names: Array(names.prefix(3))).isEmpty)
    }

    @MainActor
    func testRunNowWritesReadableBackup() throws {
        let container = try SharedStore.inMemoryContainer()
        let context = container.mainContext
        context.insert(Habit(name: "Kitap oku"))
        try context.save()
        let url = try AutoBackup.runNow(in: context, now: day(2))
        defer { try? FileManager.default.removeItem(at: url) }
        XCTAssertEqual(url.lastPathComponent, "Tohum-otomatik-2026-12-02.json")
        let file = try Backup.decode(try Data(contentsOf: url))
        XCTAssertEqual(file.habits.map(\.name), ["Kitap oku"])
    }

    // MARK: PDF

    func testPrintableDropsEmptyEntriesAndSortsByDate() {
        let entries = [
            JournalPDF.Entry(date: day(3), mood: "", prompt: "Soru", text: "İkinci"),
            JournalPDF.Entry(date: day(2), mood: "", prompt: "", text: "  "),
            JournalPDF.Entry(date: day(1), mood: "good", prompt: "", text: ""),
        ]
        XCTAssertEqual(JournalPDF.printable(entries).map(\.date), [day(1), day(3)])
    }

    func testAttributedTextContainsTitleQuestionAndText() {
        let entries = [JournalPDF.Entry(date: day(3), mood: "great", prompt: "Bugün ne oldu?", text: "Sahilde yürüdüm.")]
        let text = JournalPDF.attributedText(entries: entries, title: "Başlık").string
        XCTAssertTrue(text.hasPrefix("Başlık\n"))
        XCTAssertTrue(text.contains("Bugün ne oldu?\nSahilde yürüdüm.\n"))
        XCTAssertTrue(text.contains(JournalMood.great.emoji))
    }

    @MainActor
    func testRenderProducesPDFData() {
        let long = String(repeating: "Uzun bir günlük yazısı. ", count: 600)
        let data = JournalPDF.render(entries: [JournalPDF.Entry(date: day(3), mood: "", prompt: "", text: long)])
        XCTAssertEqual(String(decoding: data.prefix(4), as: UTF8.self), "%PDF")
        XCTAssertGreaterThan(data.count, 1000)
        let empty = JournalPDF.render(entries: [])
        XCTAssertEqual(String(decoding: empty.prefix(4), as: UTF8.self), "%PDF")
    }

    // MARK: Günlük kilidi

    @MainActor
    func testLockStateFollowsEnableAndBackground() async {
        // Testlerde kimlik doğrulama hep başarılıdır.
        let lock = JournalLock()
        XCTAssertFalse(lock.isLocked)
        let result = await lock.setEnabled(true)
        XCTAssertEqual(result, .changed)
        XCTAssertFalse(lock.isLocked, "Kilidi açan kişi o an günlüğü görmeye devam eder")
        lock.lock()
        XCTAssertTrue(lock.isLocked)
        let unlocked = await lock.unlock()
        XCTAssertTrue(unlocked)
        XCTAssertFalse(lock.isLocked)
        _ = await lock.setEnabled(false)
        lock.lock()
        XCTAssertFalse(lock.isLocked)
    }
}
