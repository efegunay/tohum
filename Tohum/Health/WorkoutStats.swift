import Foundation
import HealthKit

/// Antrenman ekranındaki mesafe, adım ve kalori. Değerler telefonun (ve varsa saatin)
/// Sağlık'a kendi yazdığı kayıtlardan, antrenmanın başlangıcından bu yana toplanarak okunur.
/// Tohum bunları ayrıca yazmaz; böylece hiçbir şey iki kez sayılmaz.
@MainActor
@Observable
final class WorkoutStats {
    static let shared = WorkoutStats()

    struct Values: Equatable {
        var meters: Double?
        var steps: Double?
        var kilocalories: Double?
    }

    private(set) var values = Values()
    private var task: Task<Void, Never>?
    private let store = HKHealthStore()

    /// Okunacak türler; izin antrenman başlarken istenir.
    nonisolated static let readTypes: Set<HKObjectType> = [
        HKQuantityType(.stepCount),
        HKQuantityType(.distanceWalkingRunning),
        HKQuantityType(.distanceCycling),
        HKQuantityType(.distanceSwimming),
        HKQuantityType(.activeEnergyBurned),
    ]

    nonisolated static func distanceType(for activityType: UInt) -> HKQuantityType {
        switch WorkoutKind(rawValue: activityType) {
        case .cycling: HKQuantityType(.distanceCycling)
        case .swimming: HKQuantityType(.distanceSwimming)
        default: HKQuantityType(.distanceWalkingRunning)
        }
    }

    /// Ekran açıkken birkaç saniyede bir yeniler.
    func start(for session: WorkoutRecorder.Active) {
        stop()
        values = Values()
        if WorkoutRecorder.isStub {
            values = Values(meters: 1250, steps: 1630, kilocalories: 84)
            return
        }
        guard WorkoutRecorder.canWrite else { return }
        task = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refresh(session)
                try? await Task.sleep(for: .seconds(10))
            }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
    }

    private func refresh(_ session: WorkoutRecorder.Active) async {
        let now = Date()
        let distanceType = Self.distanceType(for: session.activityType)
        async let meters = sum(distanceType, unit: .meter(), from: session.startedAt, to: now)
        async let steps = sum(HKQuantityType(.stepCount), unit: .count(), from: session.startedAt, to: now)
        async let energy = sum(HKQuantityType(.activeEnergyBurned), unit: .kilocalorie(), from: session.startedAt, to: now)
        let isSwimOrCycle = distanceType != HKQuantityType(.distanceWalkingRunning)
        values = Values(meters: await meters, steps: isSwimOrCycle ? nil : await steps, kilocalories: await energy)
    }

    private func sum(_ type: HKQuantityType, unit: HKUnit, from start: Date, to end: Date) async -> Double? {
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: [])
        let descriptor = HKStatisticsQueryDescriptor(
            predicate: HKSamplePredicate.quantitySample(type: type, predicate: predicate),
            options: .cumulativeSum
        )
        guard let result = try? await descriptor.result(for: store),
              let quantity = result.sumQuantity() else { return nil }
        return quantity.doubleValue(for: unit)
    }
}

enum WorkoutStatsText {
    /// 850 m ya da 1,3 km.
    static func distance(_ meters: Double) -> String {
        let measurement = Measurement(value: meters, unit: UnitLength.meters)
        if meters < 1000 {
            return measurement.formatted(.measurement(width: .abbreviated, usage: .asProvided,
                                                      numberFormatStyle: .number.precision(.fractionLength(0))))
        }
        return measurement.converted(to: .kilometers).formatted(
            .measurement(width: .abbreviated, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(1)))
        )
    }

    static func whole(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0)))
    }
}
