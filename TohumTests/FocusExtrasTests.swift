import XCTest
import SwiftData
@testable import Tohum

final class FocusExtrasTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    private typealias Live = FocusActivityAttributes.ContentState

    private func defaults() -> UserDefaults {
        let name = "focus-extras-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    private func snapshot(workedMinutes: Int = 10, of total: Int = 25) -> FocusSnapshot {
        var timer = FocusTimerState.countdown(minutes: total)
        timer.secondsRemaining = (total - workedMinutes) * 60
        return FocusSnapshot(
            habitID: UUID(), habitName: "Kitap oku", startedAt: t0, timer: timer,
            savedAt: t0.addingTimeInterval(Double(workedMinutes) * 60)
        )
    }

    // MARK: Kurtarma

    func testSnapshotRoundTrip() {
        let store = defaults()
        XCTAssertNil(FocusRecovery.load(from: store))

        var saved = snapshot()
        saved.note = "Sayfa 42"
        saved.finishedBreakSeconds = [120]
        saved.workedAtLastBreak = 300
        FocusRecovery.store(saved, in: store)
        XCTAssertEqual(FocusRecovery.load(from: store), saved)

        FocusRecovery.clear(in: store)
        XCTAssertNil(FocusRecovery.load(from: store))
    }

    func testWithoutLiveActivitySnapshotIsKeptAsSaved() {
        let saved = snapshot()
        XCTAssertEqual(saved.caughtUp(live: nil, now: t0.addingTimeInterval(3 * 60 * 60)), saved)
        XCTAssertEqual(saved.workedMinutes, 10)
    }

    /// Uygulama kapalıyken kilit ekranındaki sayaç saymaya devam etmiştir.
    func testRunningLiveActivityCatchesSnapshotUp() {
        let saved = snapshot(workedMinutes: 10)
        let now = t0.addingTimeInterval(18 * 60)
        let live = Live(phase: .running, timerStart: t0, timerEnd: t0.addingTimeInterval(25 * 60),
                        countsDown: true, pausedAt: nil)

        let caught = saved.caughtUp(live: live, now: now)
        XCTAssertEqual(caught.timer.secondsRemaining, 7 * 60)
        XCTAssertEqual(caught.workedMinutes, 18)
        XCTAssertEqual(caught.savedAt, now)
        XCTAssertFalse(caught.isOnBreak)
    }

    func testLiveActivityOnBreakCarriesBreakStart() {
        let saved = snapshot(workedMinutes: 10)
        let breakStart = t0.addingTimeInterval(12 * 60)
        let now = t0.addingTimeInterval(20 * 60)
        let live = Live(phase: .onBreak, timerStart: t0, timerEnd: breakStart.addingTimeInterval(13 * 60),
                        countsDown: true, pausedAt: breakStart)

        let caught = saved.caughtUp(live: live, now: now)
        XCTAssertTrue(caught.isOnBreak)
        XCTAssertEqual(caught.breakStartedAt, breakStart)
        XCTAssertEqual(caught.timer.secondsRemaining, 13 * 60)
        XCTAssertEqual(caught.breakSeconds(endedAt: now), [8 * 60])
    }

    func testOpenBreakIsCountedUntilEnd() {
        var saved = snapshot()
        saved.finishedBreakSeconds = [60]
        XCTAssertEqual(saved.breakSeconds(endedAt: saved.savedAt), [60])

        saved.isOnBreak = true
        saved.breakStartedAt = saved.savedAt.addingTimeInterval(-90)
        XCTAssertEqual(saved.breakSeconds(endedAt: saved.savedAt), [60, 90])
    }

    func testSavingInterruptedSessionKeepsTimeAndNote() throws {
        let context = ModelContext(try SharedStore.inMemoryContainer())
        let habit = Habit(name: "Kitap oku")
        context.insert(habit)
        var saved = snapshot(workedMinutes: 12)
        saved.habitID = habit.id
        saved.note = "  Bölüm 3 bitti  "
        saved.finishedBreakSeconds = [120]

        let session = FocusRecovery.saveInterrupted(saved, habit: habit, pendingBreakSeconds: [60], in: context)

        XCTAssertEqual(session.actualMinutes, 12)
        XCTAssertEqual(session.startedAt, t0)
        XCTAssertEqual(session.endedAt, saved.savedAt)
        XCTAssertEqual(session.breakCount, 2)
        XCTAssertEqual(session.breakMinutes, 3)
        XCTAssertEqual(session.note, "Bölüm 3 bitti")
        XCTAssertFalse(session.completed)
        XCTAssertFalse(HabitActions.isDone(habit, on: saved.savedAt), "Yarım kalan oturum alışkanlığı işaretlememeli")
    }

    // MARK: Not

    func testRecorderStoresTrimmedNote() throws {
        let context = ModelContext(try SharedStore.inMemoryContainer())
        let habit = Habit(name: "Yaz")
        context.insert(habit)
        let session = FocusSessionRecorder.save(
            habit: habit, startedAt: t0, endedAt: t0.addingTimeInterval(600),
            timer: snapshot().timer, breakSeconds: [], completed: true, note: "\nFikir: giriş paragrafı ", in: context
        )
        XCTAssertEqual(session.note, "Fikir: giriş paragrafı")
    }

    func testAppendingNoteToJournal() throws {
        let context = ModelContext(try SharedStore.inMemoryContainer())
        let now = Date()

        JournalActions.append("İlk not", date: now, in: context)
        XCTAssertEqual(JournalActions.entry(for: now, in: context)?.text, "İlk not")

        JournalActions.save(date: now, mood: .good, text: "Güzel bir gün", prompt: "Soru", in: context)
        JournalActions.append("  Odak notu  ", date: now, in: context)
        JournalActions.append("   ", date: now, in: context)

        let entry = try XCTUnwrap(JournalActions.entry(for: now, in: context))
        XCTAssertEqual(entry.text, "Güzel bir gün\n\nOdak notu")
        XCTAssertEqual(entry.mood, JournalMood.good.rawValue)
        XCTAssertEqual(entry.prompt, "Soru")
        XCTAssertEqual(try context.fetch(FetchDescriptor<JournalEntry>()).count, 1)
    }

    // MARK: Mola önerisi

    func testBreakIsSuggestedAfterAnUninterruptedStretch() {
        XCTAssertFalse(FocusCoach.suggestsBreak(workedSeconds: 24 * 60, workedAtLastBreak: 0, stretch: 25 * 60))
        XCTAssertTrue(FocusCoach.suggestsBreak(workedSeconds: 25 * 60, workedAtLastBreak: 0, stretch: 25 * 60))
        // Moladan (ya da "Sonra"dan) sonra sayım baştan başlar.
        XCTAssertFalse(FocusCoach.suggestsBreak(workedSeconds: 40 * 60, workedAtLastBreak: 25 * 60, stretch: 25 * 60))
        XCTAssertTrue(FocusCoach.suggestsBreak(workedSeconds: 50 * 60, workedAtLastBreak: 25 * 60, stretch: 25 * 60))
    }

    func testEveryFourthBreakIsLong() {
        XCTAssertEqual((0..<8).map { FocusCoach.suggestedBreakMinutes(breaksTaken: $0) }, [5, 5, 5, 15, 5, 5, 5, 15])
        XCTAssertFalse(FocusCoach.breakRanLong(breakSeconds: 299, breaksTaken: 0))
        XCTAssertTrue(FocusCoach.breakRanLong(breakSeconds: 300, breaksTaken: 0))
        XCTAssertFalse(FocusCoach.breakRanLong(breakSeconds: 300, breaksTaken: 3))
    }
}

final class FocusDurationTextTests: XCTestCase {
    func testDurationTextUsesMinutesAndHours() {
        let minute = String(localized: "dk")
        let hour = String(localized: "sa")
        XCTAssertEqual(FocusSession.durationText(minutes: 0), "0 \(minute)")
        XCTAssertEqual(FocusSession.durationText(minutes: 25), "25 \(minute)")
        XCTAssertEqual(FocusSession.durationText(minutes: 65), "1 \(hour) 5 \(minute)")
        XCTAssertEqual(FocusSession.durationText(minutes: 120), "2 \(hour)")
    }
}
