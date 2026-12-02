import Foundation

/// Yıl özeti için bir alışkanlığın girdisi.
struct YearReviewHabit: Equatable {
    var name: String
    var icon: String = "leaf"
    var completedDays: Set<Date>
    var skippedDays: Set<Date> = []
    var schedule: HabitSchedule = .everyDay
}

/// Bir yılın özeti. Hepsi kayıtlardan hesaplanır.
struct YearReview: Equatable {
    var year: Int
    /// Toplam işaret (alışkanlık × gün).
    var totalCompletions = 0
    /// En az bir alışkanlığın yapıldığı gün sayısı.
    var activeDays = 0
    var bestStreak = 0
    var bestStreakHabit: String?
    var topHabit: String?
    var topHabitIcon: String?
    var topHabitDays = 0
    var focusMinutes = 0
    var journalEntries = 0
    var topMood: JournalMood?
    /// En çok işaret yapılan ay (1...12).
    var bestMonth: Int?
    /// Aylara göre işaret sayısı (12 eleman).
    var monthly: [Int] = Array(repeating: 0, count: 12)

    var isEmpty: Bool {
        totalCompletions == 0 && focusMinutes == 0 && journalEntries == 0
    }

    static func make(
        year: Int,
        habits: [YearReviewHabit],
        focus: [(date: Date, minutes: Int)],
        journal: [(date: Date, mood: String)],
        calendar: Calendar = .current
    ) -> YearReview {
        var review = YearReview(year: year)
        func inYear(_ date: Date) -> Bool { calendar.component(.year, from: date) == year }

        var allDays = Set<Date>()
        for habit in habits {
            let days = Set(habit.completedDays.map { calendar.startOfDay(for: $0) }.filter(inYear))
            guard !days.isEmpty else { continue }
            review.totalCompletions += days.count
            allDays.formUnion(days)
            for day in days {
                review.monthly[calendar.component(.month, from: day) - 1] += 1
            }
            if days.count > review.topHabitDays {
                review.topHabitDays = days.count
                review.topHabit = habit.name
                review.topHabitIcon = habit.icon
            }
            let streak = StreakCalculator.longestStreak(
                completedDays: days,
                skippedDays: habit.skippedDays.filter(inYear),
                schedule: habit.schedule,
                calendar: calendar
            )
            if streak > review.bestStreak {
                review.bestStreak = streak
                review.bestStreakHabit = habit.name
            }
        }
        review.activeDays = allDays.count
        if let most = review.monthly.max(), most > 0 {
            review.bestMonth = (review.monthly.firstIndex(of: most) ?? 0) + 1
        }

        review.focusMinutes = focus.filter { inYear($0.date) }.reduce(0) { $0 + $1.minutes }

        let entries = journal.filter { inYear($0.date) }
        review.journalEntries = entries.count
        var tally: [JournalMood: Int] = [:]
        for entry in entries {
            if let mood = JournalMood(rawValue: entry.mood) { tally[mood, default: 0] += 1 }
        }
        // Eşitlikte sıradaki ilk ruh hali (daha olumlu olan) alınır.
        review.topMood = JournalMood.allCases.max { (tally[$0] ?? 0) < (tally[$1] ?? 0) }
            .flatMap { (tally[$0] ?? 0) > 0 ? $0 : nil }
        return review
    }

    /// Verisi olan yıllar, yeniden eskiye. Hiç veri yoksa içinde bulunulan yıl.
    static func years(dates: [Date], now: Date = Date(), calendar: Calendar = .current) -> [Int] {
        let current = calendar.component(.year, from: now)
        let found = Set(dates.map { calendar.component(.year, from: $0) }).union([current])
        return found.sorted(by: >)
    }
}
