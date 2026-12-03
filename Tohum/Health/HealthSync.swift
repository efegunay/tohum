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
    /// Bugünün değeri: toplanan verilerde gece yarısından şu ana kadarki toplam, uykuda dün gece.
    /// Veri yoksa ya da okunamadıysa nil.
    func todayTotal(for metric: HealthMetric) async -> Double?
    /// Antrenman verilerinde yalnızca filtreye uyan antrenmanlar sayılır.
    func todayTotal(for metric: HealthMetric, filter: WorkoutFilter) async -> Double?
}

extension HealthReading {
    /// Filtreyi bilmeyen okuyucular (testlerdeki sahteler) filtresiz değeri verir.
    func todayTotal(for metric: HealthMetric, filter: WorkoutFilter) async -> Double? {
        await todayTotal(for: metric)
    }
}

/// Apple Sağlık'tan yalnızca okur; hiçbir şey yazmaz.
struct HealthKitReader: HealthReading {
    private let store = HKHealthStore()

    var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    func requestAccess(to metrics: [HealthMetric]) async -> Bool {
        guard isAvailable, !metrics.isEmpty else { return false }
        let types = Set(metrics.map { $0.sampleType as HKObjectType })
        do {
            try await store.requestAuthorization(toShare: [], read: types)
            return true
        } catch {
            return false
        }
    }

    func todayTotal(for metric: HealthMetric) async -> Double? {
        await todayTotal(for: metric, filter: .none)
    }

    func todayTotal(for metric: HealthMetric, filter: WorkoutFilter) async -> Double? {
        guard isAvailable else { return nil }
        let now = Date()
        switch metric {
        case .sleepHours:
            return await lastNight(now: now)?.hours
        case .bedtime:
            return await lastNight(now: now).map { HealthMetric.bedtimeValue(for: $0.bedtime) }
        case .workoutCount:
            return await todaysWorkouts(now: now, filter: filter).map { Double($0.count) }
        case .workoutMinutes:
            return await todaysWorkouts(now: now, filter: filter).map { $0.reduce(0) { $0 + $1.duration } / 60 }
        default:
            guard let quantity = metric.quantity else { return nil }
            return await todaySum(HKQuantityType(quantity.identifier), unit: quantity.unit, now: now)
        }
    }

    private func todaySum(_ type: HKQuantityType, unit: HKUnit, now: Date) async -> Double? {
        let start = Calendar.current.startOfDay(for: now)
        let predicate = HKQuery.predicateForSamples(withStart: start, end: now, options: .strictStartDate)
        return await withCheckedContinuation { continuation in
            let query = HKStatisticsQuery(
                quantityType: type,
                quantitySamplePredicate: predicate,
                options: .cumulativeSum
            ) { _, statistics, error in
                if let sum = statistics?.sumQuantity() {
                    continuation.resume(returning: sum.doubleValue(for: unit))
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

    private func samples(of type: HKSampleType, from start: Date, to end: Date) async -> [HKSample]? {
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: [])
        return await withCheckedContinuation { continuation in
            let query = HKSampleQuery(
                sampleType: type,
                predicate: predicate,
                limit: HKObjectQueryNoLimit,
                sortDescriptors: nil
            ) { _, samples, error in
                continuation.resume(returning: error == nil ? (samples ?? []) : nil)
            }
            store.execute(query)
        }
    }

    /// Dün geceki uyku. Kayıt yoksa nil.
    private func lastNight(now: Date) async -> SleepMath.Night? {
        let window = SleepMath.window(for: now)
        guard let found = await samples(of: HKCategoryType(.sleepAnalysis), from: window.start, to: min(window.end, now)) else { return nil }
        let intervals = SleepMath.intervals(from: found)
        return SleepMath.night(from: intervals, in: window)
    }

    /// Bugün başlayan antrenmanlar. Okunamadıysa nil, hiç yoksa boş liste.
    private func todaysWorkouts(now: Date, filter: WorkoutFilter) async -> [HKWorkout]? {
        let start = Calendar.current.startOfDay(for: now)
        guard let found = await samples(of: HKObjectType.workoutType(), from: start, to: now) else { return nil }
        return found.compactMap { $0 as? HKWorkout }.filter {
            $0.startDate >= start && filter.matches(activityType: $0.workoutActivityType.rawValue, start: $0.startDate)
        }
    }
}

/// Ekran testleri için: bugün 9.000 adım atılmış, dün gece 23:30'da yatılıp 7,5 saat uyunmuş gibi davranır.
struct StubHealthReader: HealthReading {
    var isAvailable: Bool { true }
    func requestAccess(to metrics: [HealthMetric]) async -> Bool { true }
    func todayTotal(for metric: HealthMetric) async -> Double? {
        switch metric {
        case .steps: 9000
        case .sleepHours: 7.5
        case .bedtime: HealthMetric.bedtimeValue(hour: 23, minute: 30)
        default: 0
        }
    }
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
    static func shouldMark(value: Double, target: Double, alreadyDone: Bool, metric: HealthMetric = .steps) -> Bool {
        !alreadyDone && metric.isReached(value: value, target: target)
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
        // Su alışkanlığı damla düğmesinin sayacıyla da ilerler; Sağlık olmasa da işlenir.
        let linked = HabitActions.activeHabits(in: context).compactMap { habit in
            HealthMetric(typeIdentifier: habit.healthKitTypeIdentifier).map { (habit, $0) }
        }.filter { reader.isAvailable || $0.1 == .water }
        guard !linked.isEmpty else { return [] }

        let today = Calendar.current.startOfDay(for: now)
        var reached: [HealthGoalReached] = []
        for (habit, metric) in linked {
            if metric == .water {
                let water = await waterToday(reader: reader, now: now)
                HealthProgress.shared.values[habit.id] = water.liters
                let todaysLogs = (habit.logs ?? []).filter { $0.localDay == today }
                if shouldMark(value: water.liters, target: habit.targetValue, alreadyDone: todaysLogs.contains(where: \.isCompletion), metric: metric) {
                    todaysLogs.forEach(context.delete)
                    context.insert(HabitLog(habit: habit, day: now, value: water.liters, source: .healthKit))
                    reached.append(HealthGoalReached(habitID: habit.id, name: habit.name, metric: metric, target: habit.targetValue))
                } else if let log = todaysLogs.first(where: { $0.sourceRaw == LogSource.healthKit.rawValue }) {
                    // Geri alınan su hedefin altına düşürdüyse kendiliğinden konan işaret kalkar.
                    // Sağlık okunamadıysa başka uygulamaların suyu bilinmediği için işarete dokunulmaz.
                    if water.isComplete, !metric.isReached(value: water.liters, target: habit.targetValue) {
                        context.delete(log)
                    } else if log.value != water.liters {
                        log.value = water.liters
                    }
                }
                continue
            }
            // Değer okunamadıysa (ör. telefon kilitliyken Sağlık verisi kapalıdır)
            // eldeki ilerleme ve kayıtlar olduğu gibi kalır.
            guard let value = await reader.todayTotal(for: metric, filter: habit.workoutFilter) else {
                // Uyku gibi verilerde "kayıt yok" da buraya düşer; dünkü değer ekranda kalmasın.
                if metric.quantity == nil { HealthProgress.shared.values[habit.id] = nil }
                continue
            }
            HealthProgress.shared.values[habit.id] = value
            let todaysLogs = (habit.logs ?? []).filter { $0.localDay == today }
            // "Atlandı" kaydı işaret sayılmaz: gün atlanmış olsa da hedefe ulaşıldıysa atlama kalkar ve gün işaretlenir.
            if shouldMark(value: value, target: habit.targetValue, alreadyDone: todaysLogs.contains(where: \.isCompletion), metric: metric) {
                todaysLogs.forEach(context.delete)
                context.insert(HabitLog(habit: habit, day: now, value: value, source: .healthKit))
                reached.append(HealthGoalReached(habitID: habit.id, name: habit.name, metric: metric, target: habit.targetValue))
            } else if let log = todaysLogs.first(where: { $0.sourceRaw == LogSource.healthKit.rawValue }), log.value != value {
                log.value = value
            }
        }
        try? context.save()
        // Sağlık verisiyle işaretlenen gün de süreli hedefe sayılır.
        for goal in reached {
            if let habit = linked.first(where: { $0.0.id == goal.habitID })?.0 {
                HabitActions.settleGoal(habit, in: context, now: now)
            }
        }
        if !reached.isEmpty { WidgetCenter.shared.reloadAllTimelines() }
        return reached
    }

    /// Bugünkü su, litre. Sağlık'taki toplam (Tohum'un yazdıkları ve başka uygulamalar) ile
    /// Sağlık'a yazılmamış damla eklemeleri toplanır; aynı bardak iki kez sayılmaz.
    /// Sağlık okunamazsa ya da okuma izni yoksa (o zaman Sağlık 0 döner) yalnızca sayaç kullanılır.
    /// `isComplete`: başka uygulamaların suyu da biliniyor mu?
    static func waterToday(reader: HealthReading = HealthSync.reader, now: Date = Date()) async -> (liters: Double, isComplete: Bool) {
        let day = IntakeStore.today(now: now)
        let local = day.waterLiters
        let unsynced = day.entries.filter { $0.kind == .water && $0.sampleID == nil }.reduce(0) { $0 + $1.amount } / 1000
        guard reader.isAvailable else { return (local, true) }
        guard let health = await reader.todayTotal(for: .water) else { return (local, false) }
        return (max(health + unsynced, local), true)
    }
}
