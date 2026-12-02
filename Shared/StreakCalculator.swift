import Foundation

/// Streaks are never stored. They are computed from the days a habit was
/// completed, so two devices syncing can never disagree about a streak.
enum StreakCalculator {
    /// Current streak. For day-based schedules it is counted in days: consecutive
    /// scheduled days that were completed, ending today, or ending earlier when
    /// today is not done yet (the streak is still alive until midnight).
    /// Days that are not scheduled and days that were skipped on purpose neither
    /// add to the streak nor break it. For weekly goals it is counted in weeks.
    static func currentStreak(
        completedDays: Set<Date>,
        skippedDays: Set<Date> = [],
        schedule: HabitSchedule = .everyDay,
        today: Date = Date(),
        calendar: Calendar = .current
    ) -> Int {
        if case .weekly(let times) = schedule {
            let days = Set(completedDays.map { calendar.startOfDay(for: $0) })
            let skipped = Set(skippedDays.map { calendar.startOfDay(for: $0) })
            guard !days.isEmpty else { return 0 }
            return currentWeekStreak(days: days, skipped: skipped, times: times, today: today, calendar: calendar)
        }
        let tz = calendar.timeZone
        let days = Set(completedDays.map { DayNumber.number(of: $0, in: tz) })
        let skipped = Set(skippedDays.map { DayNumber.number(of: $0, in: tz) })
        guard let earliest = days.min() else { return 0 }
        var cursor = DayNumber.number(of: today, in: tz)
        var streak = 0
        var isToday = true
        while cursor >= earliest {
            if days.contains(cursor) {
                streak += 1
            } else if !isToday, schedule.isScheduled(dayNumber: cursor), !skipped.contains(cursor) {
                break
            }
            isToday = false
            cursor -= 1
        }
        return streak
    }

    static func longestStreak(
        completedDays: Set<Date>,
        skippedDays: Set<Date> = [],
        schedule: HabitSchedule = .everyDay,
        calendar: Calendar = .current
    ) -> Int {
        if case .weekly(let times) = schedule {
            let days = Set(completedDays.map { calendar.startOfDay(for: $0) })
            let skipped = Set(skippedDays.map { calendar.startOfDay(for: $0) })
            guard !days.isEmpty else { return 0 }
            return longestWeekStreak(days: days, skipped: skipped, times: times, calendar: calendar)
        }
        let tz = calendar.timeZone
        let days = Set(completedDays.map { DayNumber.number(of: $0, in: tz) })
        let skipped = Set(skippedDays.map { DayNumber.number(of: $0, in: tz) })
        guard let first = days.min(), let last = days.max() else { return 0 }
        var best = 0, run = 0
        for cursor in first...last {
            if days.contains(cursor) {
                run += 1
                best = max(best, run)
            } else if schedule.isScheduled(dayNumber: cursor), !skipped.contains(cursor) {
                run = 0
            }
        }
        return best
    }

    // MARK: Weekly goals

    private static func weekStart(_ date: Date, _ calendar: Calendar) -> Date {
        calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? calendar.startOfDay(for: date)
    }

    /// Per week: how many completions, and whether any day was skipped on purpose.
    private static func weeks(days: Set<Date>, skipped: Set<Date>, calendar: Calendar) -> (counts: [Date: Int], skippedWeeks: Set<Date>) {
        var counts: [Date: Int] = [:]
        for day in days { counts[weekStart(day, calendar), default: 0] += 1 }
        return (counts, Set(skipped.map { weekStart($0, calendar) }))
    }

    private static func currentWeekStreak(days: Set<Date>, skipped: Set<Date>, times: Int, today: Date, calendar: Calendar) -> Int {
        let (counts, skippedWeeks) = weeks(days: days, skipped: skipped, calendar: calendar)
        guard let earliest = counts.keys.min() else { return 0 }
        var cursor = weekStart(today, calendar)
        var streak = 0
        var isThisWeek = true
        while cursor >= earliest {
            if counts[cursor, default: 0] >= times {
                streak += 1
            } else if !isThisWeek, !skippedWeeks.contains(cursor) {
                // The running week can still be completed; a week with a skipped day is forgiven.
                break
            }
            isThisWeek = false
            guard let previous = calendar.date(byAdding: .weekOfYear, value: -1, to: cursor) else { break }
            cursor = previous
        }
        return streak
    }

    private static func longestWeekStreak(days: Set<Date>, skipped: Set<Date>, times: Int, calendar: Calendar) -> Int {
        let (counts, skippedWeeks) = weeks(days: days, skipped: skipped, calendar: calendar)
        guard let first = counts.keys.min(), let last = counts.keys.max() else { return 0 }
        var best = 0, run = 0
        var cursor = first
        while cursor <= last {
            if counts[cursor, default: 0] >= times {
                run += 1
                best = max(best, run)
            } else if !skippedWeeks.contains(cursor) {
                run = 0
            }
            guard let next = calendar.date(byAdding: .weekOfYear, value: 1, to: cursor) else { break }
            cursor = next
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
