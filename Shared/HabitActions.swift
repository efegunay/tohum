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
        let todaysLogs = (habit.logs ?? []).filter { $0.day == today }
        // "Atlandı" kaydı işaret sayılmaz: gün atlanmışken dokunulursa atlama kalkar ve gün işaretlenir.
        if todaysLogs.contains(where: { !$0.isSkip }) {
            todaysLogs.forEach(context.delete)
            done = false
        } else {
            todaysLogs.forEach(context.delete)
            context.insert(HabitLog(habit: habit, day: now, source: source))
            done = true
        }
        try? context.save()
        return done
    }

    static func isDone(_ habit: Habit, on date: Date = Date()) -> Bool {
        let day = Calendar.current.startOfDay(for: date)
        return (habit.logs ?? []).contains { $0.day == day && !$0.isSkip }
    }

    static func isSkipped(_ habit: Habit, on date: Date = Date()) -> Bool {
        let day = Calendar.current.startOfDay(for: date)
        return (habit.logs ?? []).contains { $0.day == day && $0.isSkip }
    }

    /// Bugünü seriyi bozmadan atlar ya da atlamayı geri alır. Atlandıysa true döner.
    /// Gün zaten işaretliyse dokunmaz.
    @discardableResult
    static func toggleSkipToday(_ habit: Habit, in context: ModelContext, now: Date = Date()) -> Bool {
        let today = Calendar.current.startOfDay(for: now)
        let todaysLogs = (habit.logs ?? []).filter { $0.day == today }
        let skips = todaysLogs.filter(\.isSkip)
        var skipped = false
        if !skips.isEmpty {
            skips.forEach(context.delete)
        } else if todaysLogs.isEmpty {
            context.insert(HabitLog(habit: habit, day: now, value: 0, source: .skipped))
            skipped = true
        }
        try? context.save()
        return skipped
    }

    static func activeHabits(in context: ModelContext) -> [Habit] {
        let descriptor = FetchDescriptor<Habit>(
            predicate: #Predicate { !$0.isArchived },
            sortBy: [SortDescriptor(\.sortOrder)]
        )
        return (try? context.fetch(descriptor)) ?? []
    }
}
