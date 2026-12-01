import Foundation
import SwiftData

/// Uygulamanın ve widget'ın ortak kullandığı işlemler.
enum HabitActions {
    /// Bugünün işaretini açar ya da kapatır. İşaretlendiyse true döner.
    @discardableResult
    static func toggleToday(_ habit: Habit, in context: ModelContext, source: LogSource = .manual, now: Date = Date()) -> Bool {
        let today = Calendar.current.startOfDay(for: now)
        let done: Bool
        if let log = (habit.logs ?? []).first(where: { $0.day == today }) {
            context.delete(log)
            done = false
        } else {
            context.insert(HabitLog(habit: habit, day: now, source: source))
            done = true
        }
        try? context.save()
        return done
    }

    static func isDone(_ habit: Habit, on date: Date = Date()) -> Bool {
        let day = Calendar.current.startOfDay(for: date)
        return (habit.logs ?? []).contains { $0.day == day }
    }

    static func activeHabits(in context: ModelContext) -> [Habit] {
        let descriptor = FetchDescriptor<Habit>(
            predicate: #Predicate { !$0.isArchived },
            sortBy: [SortDescriptor(\.sortOrder)]
        )
        return (try? context.fetch(descriptor)) ?? []
    }
}
