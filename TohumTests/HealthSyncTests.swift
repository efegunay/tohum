import XCTest
import SwiftData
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
}
