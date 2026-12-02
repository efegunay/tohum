import XCTest
@testable import Tohum

final class HealthExtrasTests: XCTestCase {
    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Istanbul")!
        return calendar
    }()

    private func day(_ day: Int, month: Int = 11, hour: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour))!
    }

    // MARK: Su ve kafein

    func testIntakeTotals() {
        var intake = IntakeDay(day: day(2, month: 12))
        intake.entries.append(.init(kind: .water, amount: 200, date: day(2, month: 12, hour: 9)))
        intake.entries.append(.init(kind: .water, amount: 500, date: day(2, month: 12, hour: 11)))
        intake.entries.append(.init(kind: .caffeine, amount: 95, date: day(2, month: 12, hour: 10)))
        XCTAssertEqual(intake.total(.water), 700)
        XCTAssertEqual(intake.waterLiters, 0.7, accuracy: 0.0001)
        XCTAssertEqual(intake.total(.caffeine), 95)
    }

    func testIntakeRollsOverOnNewDay() {
        var intake = IntakeDay(day: day(1, month: 12))
        intake.entries.append(.init(kind: .water, amount: 200, date: day(1, month: 12, hour: 23)))
        XCTAssertEqual(intake.rolled(to: day(1, month: 12, hour: 23), calendar: calendar), intake)
        let next = intake.rolled(to: day(2, month: 12, hour: 1), calendar: calendar)
        XCTAssertTrue(next.entries.isEmpty)
        XCTAssertEqual(next.day, day(2, month: 12))
    }

    func testQuickDrinkListsAreConsistent() {
        XCTAssertTrue(QuickDrink.water.allSatisfy { $0.kind == .water && $0.amount > 0 })
        XCTAssertTrue(QuickDrink.caffeine.allSatisfy { $0.kind == .caffeine && $0.amount > 0 })
        let ids = (QuickDrink.water + QuickDrink.caffeine).map(\.id)
        XCTAssertEqual(Set(ids).count, ids.count)
        XCTAssertEqual(QuickDrink.water[0].amountText, "200 ml")
        XCTAssertEqual(QuickDrink.caffeine[3].amountText, "95 mg")
    }

    func testQuickLogAddAndUndoInMemory() async {
        // Testlerde Sağlık'a yazılmaz; yalnızca sayaç değişir.
        let now = Date()
        let before = QuickLog.today(now: now).entries.count
        let added = await QuickLog.add(QuickDrink.water[0], now: now)
        XCTAssertEqual(added.entries.count, before + 1)
        XCTAssertNil(added.entries.last?.sampleID)
        let undone = await QuickLog.undoLast(now: now)
        XCTAssertEqual(undone.entries.count, before)
    }

    @MainActor
    func testWaterIntentWithoutAppBridgeAddsToCounter() async throws {
        // Widget uygulamaya ulaşamazsa ekleme yalnızca sayaca yazılır.
        let saved = IntakeBridge.addWater
        IntakeBridge.addWater = nil
        defer { IntakeBridge.addWater = saved }
        let before = IntakeStore.today().total(.water)
        _ = try await AddWaterIntent(milliliters: 500).perform()
        XCTAssertEqual(IntakeStore.today().total(.water), before + 500)
        // Saçma miktarlar yok sayılır.
        _ = try await AddWaterIntent(milliliters: 0).perform()
        _ = try await AddWaterIntent(milliliters: 99_999).perform()
        XCTAssertEqual(IntakeStore.today().total(.water), before + 500)
        _ = await QuickLog.undoLast()
    }

    @MainActor
    func testWaterIntentUsesAppBridge() async throws {
        let saved = IntakeBridge.addWater
        defer { IntakeBridge.addWater = saved }
        var received: [Double] = []
        IntakeBridge.addWater = { received.append($0) }
        _ = try await AddWaterIntent(milliliters: 200).perform()
        XCTAssertEqual(received, [200])
    }

    // MARK: Aylık ruh hali grafiği

    func testMoodScoresAreOrdered() {
        XCTAssertEqual(JournalMood.allCases.map(MoodTrends.score), [5, 4, 3, 2, 1])
        XCTAssertEqual(MoodTrends.mood(forScore: 5), .great)
        XCTAssertNil(MoodTrends.mood(forScore: 0))
    }

    func testPointsOnlyFromShownMonth() {
        let moods: [Date: JournalMood] = [day(3): .good, day(1): .bad, day(1, month: 12): .great]
        let points = MoodTrends.points(moods: moods, month: day(15), calendar: calendar)
        XCTAssertEqual(points.map(\.score), [1, 4])
        XCTAssertEqual(points.first?.day, day(1))
    }

    func testDaysBackCoversMonthStart() {
        XCTAssertEqual(MoodTrends.daysBack(toCover: day(15, month: 12), now: day(2, month: 12, hour: 10), calendar: calendar), 2)
        XCTAssertEqual(MoodTrends.daysBack(toCover: day(15), now: day(2, month: 12, hour: 10), calendar: calendar), 32)
        XCTAssertEqual(MoodTrends.daysBack(toCover: day(1, month: 1).addingTimeInterval(86_400 * 400), now: day(2, month: 12), calendar: calendar), 0)
    }

    func testFocusMinutesSumPerDay() {
        let result = MoodTrends.focusMinutes(
            sessions: [(start: day(3, hour: 9), minutes: 25), (start: day(3, hour: 15), minutes: 20), (start: day(4, hour: 9), minutes: 0)],
            calendar: calendar
        )
        XCTAssertEqual(result, [day(3): 45])
    }

    func testComparisonNeedsTwoDaysOnEachSide() {
        let moods: [Date: JournalMood] = [day(1): .great, day(2): .good, day(3): .low, day(4): .bad, day(5): .okay]
        let values: [Date: Double] = [day(1): 8, day(2): 7, day(3): 6, day(4): 5, day(5): 9]
        let result = MoodTrends.comparison(moods: moods, values: values, month: day(10), calendar: calendar)
        XCTAssertEqual(result, MoodTrends.Comparison(goodAverage: 7.5, lowAverage: 5.5, goodDays: 2, lowDays: 2))

        // Keyifsiz günlerden birinin verisi yoksa karşılaştırma yapılmaz.
        var fewer = values
        fewer[day(4)] = nil
        XCTAssertNil(MoodTrends.comparison(moods: moods, values: fewer, month: day(10), calendar: calendar))
        // Başka ayın günleri sayılmaz.
        XCTAssertNil(MoodTrends.comparison(moods: moods, values: values, month: day(10, month: 12), calendar: calendar))
    }

    func testCompanionValuesDropEmptyDaysAndOtherMonths() {
        let values: [Date: Double] = [day(2): 7, day(1): 0, day(1, month: 12): 8]
        let points = MoodTrends.values(values, in: day(20), calendar: calendar)
        XCTAssertEqual(points, [MoodTrends.Point2(day: day(2), value: 7)])
    }

    // MARK: Nabız

    func testHeartRateAverageIgnoresImplausibleReadings() {
        XCTAssertNil(HeartRateMath.average([]))
        XCTAssertNil(HeartRateMath.average([0, 400]))
        XCTAssertEqual(HeartRateMath.average([100, 120, 0]), 110)
        XCTAssertEqual(HeartRateMath.text(111.6), "112")
    }

    func testHeartRateMonitorKeepsLastPlausibleReading() {
        let monitor = HeartRateMonitor()
        monitor.record(10)
        XCTAssertNil(monitor.current)
        monitor.record(98)
        monitor.record(104)
        XCTAssertEqual(monitor.current, 104)
        XCTAssertEqual(monitor.average, 101)
        monitor.reset()
        XCTAssertNil(monitor.current)
        XCTAssertNil(monitor.average)
    }

    func testWorkoutConfigurationLocation() {
        XCTAssertEqual(WorkoutRecorder.configuration(for: WorkoutKind.walking.rawValue).locationType, .outdoor)
        XCTAssertEqual(WorkoutRecorder.configuration(for: WorkoutKind.walking.rawValue).activityType, .walking)
    }
}
