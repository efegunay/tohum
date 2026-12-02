import Foundation

/// Haftalık ilerleme: widget'taki halka ve yedi günlük şerit için.
struct WeekProgress: Equatable {
    struct Day: Equatable {
        var date: Date
        /// O gün yapılan alışkanlık sayısı.
        var done: Int
        /// O gün beklenen alışkanlık sayısı (planlı olanlar; planlı olmasa da yapılan sayılır).
        var total: Int
        var isFuture: Bool

        var fraction: Double { total > 0 ? min(1, Double(done) / Double(total)) : 0 }
    }

    struct Input {
        var completedDays: Set<Date>
        var skippedDays: Set<Date> = []
        var schedule: HabitSchedule = .everyDay
        var createdAt: Date
    }

    /// Haftanın yedi günü, takvimin ilk gününden başlayarak.
    var days: [Day]

    var done: Int { days.filter { !$0.isFuture }.reduce(0) { $0 + $1.done } }
    var total: Int { days.filter { !$0.isFuture }.reduce(0) { $0 + $1.total } }
    /// Bugüne kadar beklenenlerin ne kadarı yapıldı (0...1).
    var fraction: Double { total > 0 ? min(1, Double(done) / Double(total)) : 0 }

    static func make(habits: [Input], now: Date = Date(), calendar: Calendar = .current) -> WeekProgress {
        let today = calendar.startOfDay(for: now)
        guard let week = calendar.dateInterval(of: .weekOfYear, for: now) else { return WeekProgress(days: []) }
        let days: [Day] = (0..<7).compactMap { offset in
            guard let date = calendar.date(byAdding: .day, value: offset, to: week.start) else { return nil }
            var done = 0
            var total = 0
            for habit in habits {
                // Alışkanlık o gün henüz yoksa ya da gün bilerek atlandıysa beklenmez.
                guard date >= calendar.startOfDay(for: habit.createdAt) else { continue }
                let isDone = habit.completedDays.contains(date)
                if isDone {
                    done += 1
                    total += 1
                } else if !habit.skippedDays.contains(date), habit.schedule.isScheduled(on: date, calendar: calendar), !habit.schedule.isWeekly {
                    total += 1
                }
            }
            return Day(date: date, done: done, total: total, isFuture: date > today)
        }
        return WeekProgress(days: days)
    }
}

extension WeekProgress.Input {
    init(_ habit: Habit) {
        self.init(completedDays: habit.completedDays, skippedDays: habit.skippedDays, schedule: habit.schedule, createdAt: habit.createdAt)
    }
}
