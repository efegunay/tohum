import Foundation
import HealthKit
import Observation
import SwiftData
import WidgetKit

/// Sağlık verisini okuyan şey. Ekran testlerinde sahtesiyle değiştirilir.
protocol HealthReading {
    var isAvailable: Bool { get }
    /// Okuma izni ister. İzin ekranı gösterilemediyse false döner.
    func requestAccess(to metrics: [HealthMetric]) async -> Bool
    /// Bugün gece yarısından şu ana kadarki toplam. Veri yoksa nil.
    func todayTotal(for metric: HealthMetric) async -> Double?
}

/// Apple Sağlık'tan yalnızca okur; hiçbir şey yazmaz.
struct HealthKitReader: HealthReading {
    private let store = HKHealthStore()

    var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    func requestAccess(to metrics: [HealthMetric]) async -> Bool {
        guard isAvailable, !metrics.isEmpty else { return false }
        let types = Set(metrics.map { HKQuantityType($0.quantityIdentifier) as HKObjectType })
        do {
            try await store.requestAuthorization(toShare: [], read: types)
            return true
        } catch {
            return false
        }
    }

    func todayTotal(for metric: HealthMetric) async -> Double? {
        guard isAvailable else { return nil }
        let type = HKQuantityType(metric.quantityIdentifier)
        let start = Calendar.current.startOfDay(for: Date())
        let predicate = HKQuery.predicateForSamples(withStart: start, end: Date(), options: .strictStartDate)
        return await withCheckedContinuation { continuation in
            let query = HKStatisticsQuery(
                quantityType: type,
                quantitySamplePredicate: predicate,
                options: .cumulativeSum
            ) { _, statistics, error in
                if let sum = statistics?.sumQuantity() {
                    continuation.resume(returning: sum.doubleValue(for: metric.hkUnit))
                } else if error == nil || (error as? HKError)?.code == .errorNoData {
                    // Bugün henüz kayıt yok: değer sıfırdır. Böyle olmazsa gece yarısından
                    // sonra dünkü ilerleme ekranda kalırdı.
                    continuation.resume(returning: 0)
                } else {
                    // Okunamadı (ör. telefon kilitli): bilinmiyor.
                    continuation.resume(returning: nil)
                }
            }
            store.execute(query)
        }
    }
}

/// Ekran testleri için: bugün 9.000 adım atılmış gibi davranır.
struct StubHealthReader: HealthReading {
    var isAvailable: Bool { true }
    func requestAccess(to metrics: [HealthMetric]) async -> Bool { true }
    func todayTotal(for metric: HealthMetric) async -> Double? { metric == .steps ? 9000 : 0 }
}

/// Bugünkü Sağlık değerleri; satırlar ilerlemeyi buradan gösterir.
@Observable
final class HealthProgress {
    static let shared = HealthProgress()
    var values: [UUID: Double] = [:]
}

enum HealthSync {
    static let uiTestStubArgument = "-uiTestingHealth"

    static var reader: HealthReading = {
        if ProcessInfo.processInfo.arguments.contains(uiTestStubArgument) {
            return StubHealthReader()
        }
        return HealthKitReader()
    }()

    /// Hedefe ulaşıldıysa ve gün henüz işaretlenmediyse işaretlenmeli.
    /// Kullanıcının kaldırdığı işaret geri konmaz diye bir kural yok: değer hedefin
    /// üstündeyse alışkanlık yapılmış sayılır.
    static func shouldMark(value: Double, target: Double, alreadyDone: Bool) -> Bool {
        !alreadyDone && target > 0 && value >= target
    }

    /// Sağlık verisine bağlı alışkanlıkların bugünkü değerini okur, hedefe ulaşanları işaretler.
    /// Bir şey değiştiyse true döner.
    @MainActor
    @discardableResult
    static func syncToday(in context: ModelContext, reader: HealthReading = HealthSync.reader, now: Date = Date()) async -> Bool {
        !(await syncTodayDetailed(in: context, reader: reader, now: now)).isEmpty
    }

    /// `syncToday` ile aynı işi yapar ve bu çağrıda yeni işaretlenen alışkanlıkları döndürür.
    @MainActor
    static func syncTodayDetailed(in context: ModelContext, reader: HealthReading = HealthSync.reader, now: Date = Date()) async -> [HealthGoalReached] {
        guard reader.isAvailable else { return [] }
        let linked = HabitActions.activeHabits(in: context).compactMap { habit in
            HealthMetric(typeIdentifier: habit.healthKitTypeIdentifier).map { (habit, $0) }
        }
        guard !linked.isEmpty else { return [] }

        let today = Calendar.current.startOfDay(for: now)
        var reached: [HealthGoalReached] = []
        for (habit, metric) in linked {
            // Değer okunamadıysa (ör. telefon kilitliyken Sağlık verisi kapalıdır)
            // eldeki ilerleme ve kayıtlar olduğu gibi kalır.
            guard let value = await reader.todayTotal(for: metric) else {
                if HealthProgress.shared.values[habit.id] == nil { HealthProgress.shared.values[habit.id] = 0 }
                continue
            }
            HealthProgress.shared.values[habit.id] = value
            let todaysLogs = (habit.logs ?? []).filter { $0.day == today }
            if shouldMark(value: value, target: habit.targetValue, alreadyDone: !todaysLogs.isEmpty) {
                context.insert(HabitLog(habit: habit, day: now, value: value, source: .healthKit))
                reached.append(HealthGoalReached(habitID: habit.id, name: habit.name, metric: metric, target: habit.targetValue))
            } else if let log = todaysLogs.first(where: { $0.sourceRaw == LogSource.healthKit.rawValue }), log.value != value {
                log.value = value
            }
        }
        try? context.save()
        if !reached.isEmpty { WidgetCenter.shared.reloadAllTimelines() }
        return reached
    }
}
