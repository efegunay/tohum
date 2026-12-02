import XCTest
import SwiftData
import UserNotifications
@testable import Tohum

final class WidgetsAndRemindersTests: XCTestCase {
    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Istanbul")!
        calendar.firstWeekday = 2
        return calendar
    }()

    private func day(_ year: Int, _ month: Int, _ day: Int, hour: Int = 0, minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    // MARK: Haftalık ilerleme

    func testWeekProgressCountsOnlyDaysUpToToday() {
        // Hafta 30 Kasım Pazartesi başlar; bugün 2 Aralık Çarşamba.
        let daily = WeekProgress.Input(completedDays: [day(2026, 11, 30), day(2026, 12, 2)], createdAt: day(2026, 11, 1))
        let weekdaysOnly = WeekProgress.Input(
            completedDays: [day(2026, 12, 1)],
            schedule: .days(weekdays: [3]), // yalnızca salı
            createdAt: day(2026, 11, 1)
        )
        let progress = WeekProgress.make(habits: [daily, weekdaysOnly], now: day(2026, 12, 2, hour: 15), calendar: calendar)

        XCTAssertEqual(progress.days.count, 7)
        XCTAssertEqual(progress.days.first?.date, day(2026, 11, 30))
        XCTAssertEqual(progress.days.map(\.done), [1, 1, 1, 0, 0, 0, 0])
        XCTAssertEqual(progress.days.map(\.total).prefix(3), [1, 2, 1])
        XCTAssertEqual(progress.days.map(\.isFuture), [false, false, false, true, true, true, true])
        XCTAssertEqual(progress.done, 3)
        XCTAssertEqual(progress.total, 4)
        XCTAssertEqual(progress.fraction, 0.75, accuracy: 0.001)
    }

    func testWeekProgressIgnoresSkippedDaysAndDaysBeforeCreation() {
        let habit = WeekProgress.Input(
            completedDays: [day(2026, 12, 2)],
            skippedDays: [day(2026, 12, 1)],
            createdAt: day(2026, 12, 1, hour: 9)
        )
        let progress = WeekProgress.make(habits: [habit], now: day(2026, 12, 2, hour: 20), calendar: calendar)
        XCTAssertEqual(progress.days.map(\.total).prefix(3), [0, 0, 1])
        XCTAssertEqual(progress.fraction, 1)
        XCTAssertEqual(WeekProgress.make(habits: [], now: day(2026, 12, 2), calendar: calendar).fraction, 0)
    }

    // MARK: Bildirim düğmeleri

    func testReminderCarriesCategoryAndHabitID() {
        let id = UUID()
        let request = ReminderScheduler.makeRequest(habitID: id, name: "Kitap oku", hour: 21, minute: 30)
        XCTAssertEqual(request.content.categoryIdentifier, NotificationActions.category)
        XCTAssertEqual(request.content.userInfo[NotificationActions.habitIDKey] as? String, id.uuidString)
    }

    func testDoneActionMarksOnceAndSkipActionSkips() throws {
        let context = ModelContext(try SharedStore.inMemoryContainer())
        let read = Habit(name: "Kitap oku")
        let run = Habit(name: "Koşu")
        let sugar = Habit(name: "Şeker")
        sugar.kind = .quit
        [read, run, sugar].forEach(context.insert)
        try context.save()

        XCTAssertTrue(NotificationActions.handle(action: NotificationActions.doneAction, habitID: read.id, in: context))
        XCTAssertTrue(HabitActions.isDone(read))
        XCTAssertFalse(NotificationActions.handle(action: NotificationActions.doneAction, habitID: read.id, in: context),
                       "İkinci dokunuş işareti kaldırmamalı")
        XCTAssertTrue(HabitActions.isDone(read))

        XCTAssertTrue(NotificationActions.handle(action: NotificationActions.skipAction, habitID: run.id, in: context))
        XCTAssertTrue(HabitActions.isSkipped(run))
        XCTAssertFalse(NotificationActions.handle(action: NotificationActions.skipAction, habitID: read.id, in: context),
                       "Yapılmış gün atlanmaz")

        XCTAssertFalse(NotificationActions.handle(action: NotificationActions.doneAction, habitID: sugar.id, in: context))
        XCTAssertFalse(NotificationActions.handle(action: UNNotificationDefaultActionIdentifier, habitID: run.id, in: context))
        XCTAssertFalse(NotificationActions.handle(action: NotificationActions.doneAction, habitID: UUID(), in: context))
    }

    // MARK: Hatırlatma saati önerisi

    func testUsualMinuteNeedsEnoughSamplesAndUsesMedian() {
        let few = (1...4).map { day(2026, 11, $0, hour: 8, minute: 40) }
        XCTAssertNil(ReminderSuggestion.usualMinute(dates: few, calendar: calendar))

        let dates = [
            day(2026, 11, 1, hour: 8, minute: 38), day(2026, 11, 2, hour: 8, minute: 44),
            day(2026, 11, 3, hour: 8, minute: 41), day(2026, 11, 4, hour: 23, minute: 5),
            day(2026, 11, 5, hour: 8, minute: 30),
        ]
        XCTAssertEqual(ReminderSuggestion.usualMinute(dates: dates, calendar: calendar), 8 * 60 + 40)
        XCTAssertEqual(ReminderSuggestion.text(minute: 8 * 60 + 40), "08:40")
    }

    // MARK: Akşam özeti

    func testEveningContentListsPendingAndFlagsRisk() throws {
        XCTAssertNil(EveningNudge.content(for: []))
        XCTAssertNil(EveningNudge.content(for: [.init(name: "Kitap oku", isPending: false, streak: 9)]))

        let calm = EveningNudge.content(for: [
            .init(name: "Kitap oku", isPending: true, streak: 1),
            .init(name: "Su iç", isPending: true, streak: 0),
            .init(name: "Koşu", isPending: false, streak: 7),
        ])
        // Metinler test ortamının diline göre çevrilir; burada dile bağlı olmayan kısımlar doğrulanır.
        XCTAssertEqual(calm?.title, String(localized: "Günü kapatmadan"))
        XCTAssertEqual(calm?.body.contains("Kitap oku, Su iç"), true)
        XCTAssertEqual(calm?.body.contains("Koşu"), false)

        let risky = EveningNudge.content(for: [
            .init(name: "A", isPending: true, streak: 3),
            .init(name: "B", isPending: true, streak: 12),
            .init(name: "C", isPending: true, streak: 0),
            .init(name: "D", isPending: true, streak: 0),
            .init(name: "E", isPending: true, streak: 0),
        ])
        XCTAssertEqual(risky?.title, String(localized: "Serin tehlikede"))
        XCTAssertNotEqual(risky?.title, calm?.title)
        let body = try XCTUnwrap(risky?.body)
        XCTAssertTrue(body.contains("A, B, C"))
        // İlk üçten sonrası adla değil sayıyla anılır; en uzun seri (B, 12 gün) ayrıca söylenir.
        XCTAssertFalse(body.contains("D"))
        XCTAssertTrue(body.contains("2"))
        XCTAssertTrue(body.contains("12"))
        XCTAssertEqual(body.components(separatedBy: "B").count, 3)
    }

    func testEveningItemsFollowScheduleSkipAndKind() throws {
        let context = ModelContext(try SharedStore.inMemoryContainer())
        let now = Date()
        let read = Habit(name: "Kitap oku")
        let done = Habit(name: "Su iç")
        let skipped = Habit(name: "Koşu")
        let quit = Habit(name: "Şeker")
        quit.kind = .quit
        let otherDay = Habit(name: "Yüzme")
        let weekday = Calendar.current.component(.weekday, from: now)
        otherDay.weekdaysMask = HabitSchedule.mask(for: [weekday % 7 + 1])
        [read, done, skipped, quit, otherDay].forEach(context.insert)
        HabitActions.toggleToday(done, in: context, now: now)
        HabitActions.toggleSkipToday(skipped, in: context, now: now)

        XCTAssertTrue(EveningNudge.item(for: read, on: now).isPending)
        XCTAssertFalse(EveningNudge.item(for: done, on: now).isPending)
        XCTAssertFalse(EveningNudge.item(for: skipped, on: now).isPending)
        XCTAssertFalse(EveningNudge.item(for: quit, on: now).isPending)
        XCTAssertFalse(EveningNudge.item(for: otherDay, on: now).isPending)

        // Yarın için: bugün yapılan alışkanlık da yeniden beklenir ve serisi korunur.
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: now)!
        let tomorrowDone = EveningNudge.item(for: done, on: tomorrow, assumeUndone: true)
        XCTAssertTrue(tomorrowDone.isPending)
        XCTAssertEqual(tomorrowDone.streak, 1)
        XCTAssertEqual(EveningNudge.item(for: read, on: tomorrow, assumeUndone: true).streak, 0)
    }

    func testEveningIdentifierIsPerDay() {
        XCTAssertEqual(EveningNudge.identifier(for: day(2026, 12, 2, hour: 21), calendar: calendar), "evening-nudge-20261202")
    }
}
