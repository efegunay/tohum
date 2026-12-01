import Foundation
import HealthKit

/// İçgörüler için geçmiş günlerin Sağlık değerleri. Yalnızca okur.
protocol HealthHistoryReading {
    /// Son `days` günün (bugün dahil) günlük değerleri; anahtar günün başlangıcıdır. Verisi olmayan gün yer almaz.
    func dailyValues(for metric: HealthMetric, days: Int, now: Date) async -> [Date: Double]
}

enum HealthInsights {
    /// İçgörüler varsayılan olarak kapalıdır; kullanıcı Sağlık ayarlarından açar.
    static let defaultsKey = "healthInsights"
    /// İçgörülerde kullanılan veriler ve varsayılan eşikleri.
    static let metrics: [HealthMetric] = [.sleepHours, .steps, .exerciseMinutes]
    static let windowDays = 30

    static var isEnabled: Bool { UserDefaults.standard.bool(forKey: defaultsKey) }

    static var reader: HealthHistoryReading = {
        if ProcessInfo.processInfo.arguments.contains(HealthSync.uiTestStubArgument) {
            return StubHealthHistory()
        }
        return HealthKitHistory()
    }()
}

struct HealthKitHistory: HealthHistoryReading {
    private let store = HKHealthStore()

    func dailyValues(for metric: HealthMetric, days: Int, now: Date) async -> [Date: Double] {
        guard SharedStore.currentMode == .cloud, HKHealthStore.isHealthDataAvailable(), days > 0 else { return [:] }
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        guard let first = calendar.date(byAdding: .day, value: -(days - 1), to: today) else { return [:] }
        if let quantity = metric.quantity {
            return await dailySums(HKQuantityType(quantity.identifier), unit: quantity.unit, from: first, to: now)
        }
        if metric == .sleepHours {
            return await nightlySleep(from: first, days: days, now: now)
        }
        return [:]
    }

    private func dailySums(_ type: HKQuantityType, unit: HKUnit, from first: Date, to now: Date) async -> [Date: Double] {
        let predicate = HKQuery.predicateForSamples(withStart: first, end: now, options: .strictStartDate)
        return await withCheckedContinuation { continuation in
            let query = HKStatisticsCollectionQuery(
                quantityType: type,
                quantitySamplePredicate: predicate,
                options: .cumulativeSum,
                anchorDate: first,
                intervalComponents: DateComponents(day: 1)
            )
            query.initialResultsHandler = { _, collection, _ in
                var result: [Date: Double] = [:]
                collection?.enumerateStatistics(from: first, to: now) { statistics, _ in
                    if let sum = statistics.sumQuantity() {
                        result[statistics.startDate] = sum.doubleValue(for: unit)
                    }
                }
                continuation.resume(returning: result)
            }
            store.execute(query)
        }
    }

    private func nightlySleep(from first: Date, days: Int, now: Date) async -> [Date: Double] {
        let calendar = Calendar.current
        let start = SleepMath.window(for: first).start
        let predicate = HKQuery.predicateForSamples(withStart: start, end: now, options: [])
        let samples: [HKSample] = await withCheckedContinuation { continuation in
            let query = HKSampleQuery(
                sampleType: HKCategoryType(.sleepAnalysis),
                predicate: predicate,
                limit: HKObjectQueryNoLimit,
                sortDescriptors: nil
            ) { _, found, _ in
                continuation.resume(returning: found ?? [])
            }
            store.execute(query)
        }
        let intervals = SleepMath.intervals(from: samples)
        var result: [Date: Double] = [:]
        for offset in 0..<days {
            guard let day = calendar.date(byAdding: .day, value: offset, to: first) else { continue }
            if let night = SleepMath.night(from: intervals, in: SleepMath.window(for: day)) {
                result[day] = night.hours
            }
        }
        return result
    }
}

/// Ekran testleri için: her gün 7,5 saat uyku ve 9.000 adım.
struct StubHealthHistory: HealthHistoryReading {
    func dailyValues(for metric: HealthMetric, days: Int, now: Date) async -> [Date: Double] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        let value: Double
        switch metric {
        case .sleepHours: value = 7.5
        case .steps: value = 9000
        default: return [:]
        }
        var result: [Date: Double] = [:]
        for offset in 0..<days {
            if let day = calendar.date(byAdding: .day, value: -offset, to: today) { result[day] = value }
        }
        return result
    }
}
