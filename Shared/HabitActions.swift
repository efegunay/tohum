import Foundation
import SwiftData

/// Uygulamanın ve widget'ın ortak kullandığı işlemler.
enum HabitActions {
    /// Bugünün işaretini açar ya da kapatır. İşaretlendiyse true döner.
    @discardableResult
    static func toggleToday(_ habit: Habit, in context: ModelContext, source: LogSource = .manual, now: Date = Date()) -> Bool {
        let today = Calendar.current.startOfDay(for: now)
        let done: Bool
        // İki cihazda aynı gün işaretlenmişse iCloud'dan sonra aynı güne ait
        // birden fazla kayıt olabilir; işareti kaldırırken hepsi silinir.
        let todaysLogs = (habit.logs ?? []).filter { $0.localDay == today }
        if habit.kind == .quit {
            // Bırakma alışkanlığı kendiliğinden tutar; dokunmak kaçamağı kaydeder ya da geri alır.
            let slips = todaysLogs.filter(\.isSlip)
            if slips.isEmpty {
                todaysLogs.forEach(context.delete)
                context.insert(HabitLog(habit: habit, day: now, value: 0, source: .slip))
                done = false
            } else {
                slips.forEach(context.delete)
                done = true
            }
            try? context.save()
            settleGoal(habit, in: context, now: now)
            return done
        }
        // "Atlandı" ve ara sayım kayıtları işaret sayılmaz: böyle bir günde dokunulursa gün işaretlenir.
        if todaysLogs.contains(where: \.isCompletion) {
            todaysLogs.forEach(context.delete)
            done = false
        } else {
            todaysLogs.forEach(context.delete)
            let value = habit.kind == .count ? max(habit.targetValue, 1) : 1
            context.insert(HabitLog(habit: habit, day: now, value: value, source: source))
            done = true
        }
        try? context.save()
        settleGoal(habit, in: context, now: now)
        return done
    }

    static func isDone(_ habit: Habit, on date: Date = Date()) -> Bool {
        let day = Calendar.current.startOfDay(for: date)
        if habit.kind == .quit {
            // Oluşturulmadan önceki günler sayılmaz; sonrası kaçamak yoksa tutmuştur.
            guard day >= Calendar.current.startOfDay(for: habit.createdAt) else { return false }
            return !(habit.logs ?? []).contains { $0.localDay == day && $0.isSlip }
        }
        return (habit.logs ?? []).contains { $0.localDay == day && $0.isCompletion }
    }

    static func isSkipped(_ habit: Habit, on date: Date = Date()) -> Bool {
        let day = Calendar.current.startOfDay(for: date)
        return (habit.logs ?? []).contains { $0.localDay == day && $0.isSkip }
    }

    /// Bugünü seriyi bozmadan atlar ya da atlamayı geri alır. Atlandıysa true döner.
    /// Gün zaten işaretliyse dokunmaz.
    @discardableResult
    static func toggleSkipToday(_ habit: Habit, in context: ModelContext, now: Date = Date()) -> Bool {
        let today = Calendar.current.startOfDay(for: now)
        let todaysLogs = (habit.logs ?? []).filter { $0.localDay == today }
        let skips = todaysLogs.filter(\.isSkip)
        var skipped = false
        if !skips.isEmpty {
            skips.forEach(context.delete)
        } else if habit.kind != .quit, !todaysLogs.contains(where: \.isCompletion) {
            // Ara sayım varsa silinir: atlanan gün sayılmaz.
            todaysLogs.forEach(context.delete)
            context.insert(HabitLog(habit: habit, day: now, value: 0, source: .skipped))
            skipped = true
        }
        try? context.save()
        return skipped
    }

    /// Sayılan alışkanlıkta bugünkü sayımı `amount` kadar değiştirir (eksi değer azaltır).
    /// Hedefe ulaşınca gün tamamlanmış olur; altına düşerse yeniden ara kayda döner.
    /// Bugünkü yeni sayımı döndürür.
    @discardableResult
    static func increment(_ habit: Habit, by amount: Double = 1, in context: ModelContext, source: LogSource = .manual, now: Date = Date()) -> Double {
        let today = Calendar.current.startOfDay(for: now)
        let todaysLogs = (habit.logs ?? []).filter { $0.localDay == today }
        todaysLogs.filter(\.isSkip).forEach(context.delete)
        let counted = todaysLogs.filter { !$0.isSkip }
        // İki cihazdan gelen çift kayıt varsa en büyüğü kalır.
        let log = counted.max { $0.value < $1.value }
        counted.filter { $0 !== log }.forEach(context.delete)

        let target = max(habit.targetValue, 1)
        let newValue = max(0, (log?.value ?? 0) + amount)
        if newValue <= 0 {
            if let log { context.delete(log) }
        } else if let log {
            log.value = newValue
            log.sourceRaw = (newValue >= target ? source : .partial).rawValue
        } else {
            context.insert(HabitLog(habit: habit, day: now, value: newValue, source: newValue >= target ? source : .partial))
        }
        try? context.save()
        settleGoal(habit, in: context, now: now)
        return newValue
    }

    /// Kayıt değiştikten sonra süreli hedefi kontrol eder: ulaşıldıysa rozet verir.
    /// Kayıtlar önce kaydedilir ki ilişki (habit.logs) güncel olsun.
    static func settleGoal(_ habit: Habit, in context: ModelContext, now: Date = Date()) {
        guard habit.goalTarget > 0 else { return }
        let hadBadge = habit.goalReachedAt != nil
        habit.settleGoal(now: now)
        if hadBadge != (habit.goalReachedAt != nil) { try? context.save() }
    }

    /// Alışkanlığı arşive alır ya da geri getirir. Kayıtlar silinmez.
    static func setArchived(_ habit: Habit, _ archived: Bool, in context: ModelContext) {
        habit.isArchived = archived
        if !archived {
            // Geri gelen alışkanlık listenin sonuna eklenir.
            let last = activeHabits(in: context).filter { $0.id != habit.id }.map(\.sortOrder).max() ?? -1
            habit.sortOrder = last + 1
        }
        try? context.save()
    }

    /// Sürükleyerek sıralama: verilen sıraya göre `sortOrder` yeniden yazılır.
    static func reorder(_ habits: [Habit], in context: ModelContext) {
        for (index, habit) in habits.enumerated() where habit.sortOrder != index {
            habit.sortOrder = index
        }
        try? context.save()
    }

    static func activeHabits(in context: ModelContext) -> [Habit] {
        let descriptor = FetchDescriptor<Habit>(
            predicate: #Predicate { !$0.isArchived },
            sortBy: [SortDescriptor(\.sortOrder)]
        )
        return (try? context.fetch(descriptor)) ?? []
    }
}

extension Habit {
    /// AI isteklerine girebilir mi? Sağlık verisiyle işaretlenen alışkanlığın durumu
    /// Sağlık'tan türediği için üçüncü taraflara gönderilmez.
    var isAIShareable: Bool {
        (healthKitTypeIdentifier ?? "").isEmpty
    }
}

