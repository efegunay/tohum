import XCTest
import SwiftData
import UserNotifications
@testable import Tohum

private struct FakeHealth: HealthReading {
    var values: [HealthMetric: Double]
    var isAvailable = true
    func requestAccess(to metrics: [HealthMetric]) async -> Bool { true }
    func todayTotal(for metric: HealthMetric) async -> Double? { values[metric] }
}

final class HealthSyncTests: XCTestCase {
    func testMetricRoundTripsThroughStoredIdentifier() {
        for metric in HealthMetric.allCases {
            XCTAssertEqual(HealthMetric(typeIdentifier: metric.typeIdentifier), metric)
        }
        XCTAssertNil(HealthMetric(typeIdentifier: nil))
        XCTAssertNil(HealthMetric(typeIdentifier: "bilinmeyen"))
    }

    func testParseTargetAcceptsCommaAndRejectsNonsense() {
        XCTAssertEqual(HealthMetric.parseTarget("8000"), 8000)
        XCTAssertEqual(HealthMetric.parseTarget(" 2,5 "), 2.5)
        XCTAssertNil(HealthMetric.parseTarget(""))
        XCTAssertNil(HealthMetric.parseTarget("0"))
        XCTAssertNil(HealthMetric.parseTarget("-3"))
        XCTAssertNil(HealthMetric.parseTarget("abc"))
    }

    func testShouldMarkOnlyWhenTargetReachedAndNotDone() {
        XCTAssertTrue(HealthSync.shouldMark(value: 8000, target: 8000, alreadyDone: false))
        XCTAssertFalse(HealthSync.shouldMark(value: 7999, target: 8000, alreadyDone: false))
        XCTAssertFalse(HealthSync.shouldMark(value: 9000, target: 8000, alreadyDone: true))
        XCTAssertFalse(HealthSync.shouldMark(value: 5, target: 0, alreadyDone: false))
    }

    @MainActor
    func testSyncMarksLinkedHabitsThatReachedTarget() async throws {
        let context = ModelContext(try SharedStore.inMemoryContainer())
        let walk = Habit(name: "Yürüyüş")
        walk.healthKitTypeIdentifier = HealthMetric.steps.typeIdentifier
        walk.targetValue = 8000
        let water = Habit(name: "Su"); water.sortOrder = 1
        water.healthKitTypeIdentifier = HealthMetric.water.typeIdentifier
        water.targetValue = 2
        let plain = Habit(name: "Kitap"); plain.sortOrder = 2
        [walk, water, plain].forEach(context.insert)
        try context.save()

        let reader = FakeHealth(values: [.steps: 9000, .water: 1.5])
        let changed = await HealthSync.syncToday(in: context, reader: reader)

        XCTAssertTrue(changed)
        XCTAssertTrue(HabitActions.isDone(walk))
        XCTAssertEqual(walk.logs?.first?.sourceRaw, LogSource.healthKit.rawValue)
        XCTAssertEqual(walk.logs?.first?.value, 9000)
        XCTAssertFalse(HabitActions.isDone(water))
        XCTAssertFalse(HabitActions.isDone(plain))
        XCTAssertEqual(HealthProgress.shared.values[water.id], 1.5)

        // İkinci çalıştırma yeni kayıt eklemez, yalnızca değeri günceller.
        let again = await HealthSync.syncToday(in: context, reader: FakeHealth(values: [.steps: 9500, .water: 1.5]))
        XCTAssertFalse(again)
        XCTAssertEqual(walk.logs?.count, 1)
        XCTAssertEqual(walk.logs?.first?.value, 9500)
    }

    @MainActor
    func testSyncDoesNothingWhenHealthUnavailable() async throws {
        let context = ModelContext(try SharedStore.inMemoryContainer())
        let walk = Habit(name: "Yürüyüş")
        walk.healthKitTypeIdentifier = HealthMetric.steps.typeIdentifier
        walk.targetValue = 10
        context.insert(walk)
        let changed = await HealthSync.syncToday(in: context, reader: FakeHealth(values: [.steps: 100], isAvailable: false))
        XCTAssertFalse(changed)
        XCTAssertFalse(HabitActions.isDone(walk))
    }

    @MainActor
    func testDetailedSyncReportsNewlyMarkedHabitsOnce() async throws {
        let context = ModelContext(try SharedStore.inMemoryContainer())
        let walk = Habit(name: "Yürüyüş")
        walk.healthKitTypeIdentifier = HealthMetric.steps.typeIdentifier
        walk.targetValue = 8000
        context.insert(walk)
        try context.save()

        let first = await HealthSync.syncTodayDetailed(in: context, reader: FakeHealth(values: [.steps: 8200]))
        XCTAssertEqual(first, [HealthGoalReached(habitID: walk.id, name: "Yürüyüş", metric: .steps, target: 8000)])
        let second = await HealthSync.syncTodayDetailed(in: context, reader: FakeHealth(values: [.steps: 9000]))
        XCTAssertTrue(second.isEmpty)
    }

    @MainActor
    func testUnreadableValueKeepsExistingLogAndProgress() async throws {
        let context = ModelContext(try SharedStore.inMemoryContainer())
        let walk = Habit(name: "Yürüyüş")
        walk.healthKitTypeIdentifier = HealthMetric.steps.typeIdentifier
        walk.targetValue = 8000
        context.insert(walk)
        try context.save()
        _ = await HealthSync.syncToday(in: context, reader: FakeHealth(values: [.steps: 9000]))

        // Telefon kilitliyken değer okunamaz: kayıt ve ilerleme sıfırlanmamalı.
        let changed = await HealthSync.syncToday(in: context, reader: FakeHealth(values: [:]))
        XCTAssertFalse(changed)
        XCTAssertEqual(walk.logs?.first?.value, 9000)
        XCTAssertEqual(HealthProgress.shared.values[walk.id], 9000)
    }

    func testBackgroundMetricsIgnoreArchivedAndUnlinkedHabits() {
        let walk = Habit(name: "Yürüyüş")
        walk.healthKitTypeIdentifier = HealthMetric.steps.typeIdentifier
        let water = Habit(name: "Su")
        water.healthKitTypeIdentifier = HealthMetric.water.typeIdentifier
        water.isArchived = true
        let plain = Habit(name: "Kitap")
        XCTAssertEqual(HealthBackground.metrics(for: [walk, water, plain]), [.steps])
    }

    func testGoalNotificationIsOncePerHabitPerDay() {
        let id = UUID()
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Istanbul")!
        let morning = calendar.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 9))!
        let evening = calendar.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 22))!
        let nextDay = calendar.date(from: DateComponents(year: 2026, month: 12, day: 2, hour: 9))!
        let a = HealthGoalNotifier.identifier(habitID: id, day: morning, calendar: calendar)
        XCTAssertEqual(a, "health-goal-\(id.uuidString)-20261201")
        XCTAssertEqual(a, HealthGoalNotifier.identifier(habitID: id, day: evening, calendar: calendar))
        XCTAssertNotEqual(a, HealthGoalNotifier.identifier(habitID: id, day: nextDay, calendar: calendar))
        // Hatırlatıcı temizliği bu bildirimlere dokunmamalı.
        XCTAssertTrue(ReminderScheduler.staleIdentifiers(pending: [a], wanted: []).isEmpty)
    }

    func testGoalNotificationContent() {
        let goal = HealthGoalReached(habitID: UUID(), name: "Yürüyüş", metric: .steps, target: 8000)
        let request = HealthGoalNotifier.makeRequest(for: goal)
        XCTAssertEqual(request.content.title, "Yürüyüş")
        XCTAssertTrue(request.content.body.contains(HealthMetric.steps.amountText(8000)))
        XCTAssertNil(request.trigger)
    }

    func testStoredIdentifiersAreUnique() {
        XCTAssertEqual(Set(HealthMetric.allCases.map(\.typeIdentifier)).count, HealthMetric.allCases.count)
    }

    func testBedtimeValueOrdersEveningBeforeAfterMidnight() {
        XCTAssertEqual(HealthMetric.bedtimeValue(hour: 23, minute: 30), 5.5)
        XCTAssertEqual(HealthMetric.bedtimeValue(hour: 0, minute: 0), 6)
        XCTAssertEqual(HealthMetric.bedtimeValue(hour: 1, minute: 15), 7.25)
        XCTAssertEqual(HealthMetric.clockText(fromBedtimeValue: 5.5), "23:30")
        XCTAssertEqual(HealthMetric.clockText(fromBedtimeValue: 6), "00:00")
        XCTAssertEqual(HealthMetric.clockText(fromBedtimeValue: 7.25), "01:15")
        // 00:00 hedefi: 23:30 tutar, 00:30 tutmaz.
        let target = HealthMetric.bedtime.defaultTarget
        XCTAssertTrue(HealthMetric.bedtime.isReached(value: HealthMetric.bedtimeValue(hour: 23, minute: 30), target: target))
        XCTAssertTrue(HealthMetric.bedtime.isReached(value: target, target: target))
        XCTAssertFalse(HealthMetric.bedtime.isReached(value: HealthMetric.bedtimeValue(hour: 0, minute: 30), target: target))
        XCTAssertTrue(HealthMetric.sleepHours.isReached(value: 7.2, target: 7))
        XCTAssertFalse(HealthMetric.sleepHours.isReached(value: 6.9, target: 7))
    }

    private func sleepCalendar() -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Istanbul")!
        return calendar
    }

    private func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        sleepCalendar().date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    func testSleepWindowRunsFromPreviousEveningToThisEvening() {
        let window = SleepMath.window(for: date(2, 9), calendar: sleepCalendar())
        XCTAssertEqual(window.start, date(1, 18))
        XCTAssertEqual(window.end, date(2, 18))
    }

    func testSleepPrefersAsleepSamplesAndMergesOverlaps() {
        let window = SleepMath.window(for: date(2, 9), calendar: sleepCalendar())
        let night = SleepMath.night(from: [
            .init(start: date(1, 23, 30), end: date(2, 7), asleep: false),      // yatakta: 7,5 saat
            .init(start: date(1, 23, 45), end: date(2, 3), asleep: true),       // 3,25 saat
            .init(start: date(2, 2), end: date(2, 3), asleep: true),            // aynı zaman, ikinci kaynak
            .init(start: date(2, 3, 30), end: date(2, 6, 45), asleep: true),    // 3,25 saat
        ], in: window)
        XCTAssertEqual(night?.hours ?? 0, 6.5, accuracy: 0.001)
        XCTAssertEqual(night?.bedtime, date(1, 23, 30))
    }

    func testSleepFallsBackToInBedAndIgnoresNap() {
        let window = SleepMath.window(for: date(2, 9), calendar: sleepCalendar())
        let night = SleepMath.night(from: [
            .init(start: date(1, 19), end: date(1, 19, 30), asleep: false),     // şekerleme
            .init(start: date(2, 0, 15), end: date(2, 7, 15), asleep: false),
        ], in: window)
        XCTAssertEqual(night?.hours ?? 0, 7.5, accuracy: 0.001)
        XCTAssertEqual(night?.bedtime, date(2, 0, 15))
    }

    func testSleepIgnoresSamplesOutsideWindow() {
        let window = SleepMath.window(for: date(2, 9), calendar: sleepCalendar())
        XCTAssertNil(SleepMath.night(from: [], in: window))
        XCTAssertNil(SleepMath.night(from: [.init(start: date(1, 1), end: date(1, 8), asleep: true)], in: window))
        // Bu akşam erken başlayan uyku yarına yazılır.
        XCTAssertNil(SleepMath.night(from: [.init(start: date(2, 21), end: date(2, 23), asleep: true)], in: window))
    }

    @MainActor
    func testSyncMarksBedtimeHabitWhenInBedEarlyEnough() async throws {
        let context = ModelContext(try SharedStore.inMemoryContainer())
        let early = Habit(name: "Erken yat")
        early.healthKitTypeIdentifier = HealthMetric.bedtime.typeIdentifier
        early.targetValue = HealthMetric.bedtimeValue(hour: 0, minute: 0)
        context.insert(early)
        try context.save()

        let late = await HealthSync.syncToday(in: context, reader: FakeHealth(values: [.bedtime: HealthMetric.bedtimeValue(hour: 1, minute: 0)]))
        XCTAssertFalse(late)
        XCTAssertFalse(HabitActions.isDone(early))
        let onTime = await HealthSync.syncToday(in: context, reader: FakeHealth(values: [.bedtime: HealthMetric.bedtimeValue(hour: 23, minute: 30)]))
        XCTAssertTrue(onTime)
        XCTAssertTrue(HabitActions.isDone(early))
    }

    func testProgressTextShowsOnlyTargetWhenNoBedtimeYet() {
        XCTAssertEqual(HealthMetric.bedtime.progressText(value: 5.5, target: 6), "23:30 / 00:00")
        XCTAssertTrue(HealthMetric.bedtime.progressText(value: nil, target: 6).contains("00:00"))
    }
}
