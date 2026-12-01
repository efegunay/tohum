import Foundation

/// Streaks are never stored. They are computed from the days a habit was
/// completed, so two devices syncing can never disagree about a streak.
enum StreakCalculator {
    /// Number of consecutive completed days ending today, or ending yesterday
    /// when today is not done yet (the streak is still alive until midnight).
    static func currentStreak(completedDays: Set<Date>, today: Date = Date(), calendar: Calendar = .current) -> Int {
        let days = Set(completedDays.map { calendar.startOfDay(for: $0) })
        var cursor = calendar.startOfDay(for: today)
        if !days.contains(cursor) {
            guard let yesterday = calendar.date(byAdding: .day, value: -1, to: cursor) else { return 0 }
            cursor = yesterday
        }
        var streak = 0
        while days.contains(cursor) {
            streak += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: cursor) else { break }
            cursor = previous
        }
        return streak
    }

    static func longestStreak(completedDays: Set<Date>, calendar: Calendar = .current) -> Int {
        let days = Set(completedDays.map { calendar.startOfDay(for: $0) }).sorted()
        var best = 0, run = 0
        var previous: Date?
        for day in days {
            if let p = previous, calendar.date(byAdding: .day, value: 1, to: p) == day {
                run += 1
            } else {
                run = 1
            }
            best = max(best, run)
            previous = day
        }
        return best
    }

    /// Completion flags for the last 7 days, oldest first, for the dot strip.
    static func lastSevenDays(completedDays: Set<Date>, today: Date = Date(), calendar: Calendar = .current) -> [Bool] {
        let days = Set(completedDays.map { calendar.startOfDay(for: $0) })
        let start = calendar.startOfDay(for: today)
        return (0..<7).reversed().map { offset in
            guard let day = calendar.date(byAdding: .day, value: -offset, to: start) else { return false }
            return days.contains(day)
        }
    }
}
