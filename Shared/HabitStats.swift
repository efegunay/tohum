import Foundation

/// Bir alışkanlığın istatistikleri. Hepsi kayıtlardan hesaplanır, hiçbiri saklanmaz.
struct HabitStats: Equatable {
    let currentStreak: Int
    let longestStreak: Int
    let totalDays: Int
    /// Son 30 günde (ya da alışkanlık daha yeniyse oluşturulduğundan beri) tamamlanan günlerin oranı, 0...1.
    let completionRate: Double
    /// Son 35 günün (5 hafta) tamamlanma durumu, en eski gün başta.
    let recentDays: [Bool]

    static let rateWindow = 30
    static let gridDays = 35

    init(
        completedDays: Set<Date>,
        createdAt: Date,
        skippedDays: Set<Date> = [],
        schedule: HabitSchedule = .everyDay,
        today: Date = Date(),
        calendar: Calendar = .current,
        brokenToday: Bool = false
    ) {
        let tz = calendar.timeZone
        let days = Set(completedDays.map { DayNumber.start(of: DayNumber.number(of: $0, in: tz), calendar: calendar) })
        let start = calendar.startOfDay(for: today)

        currentStreak = brokenToday ? 0 : StreakCalculator.currentStreak(completedDays: days, skippedDays: skippedDays, schedule: schedule, today: today, calendar: calendar)
        longestStreak = StreakCalculator.longestStreak(completedDays: days, skippedDays: skippedDays, schedule: schedule, calendar: calendar)
        totalDays = days.count

        // Alışkanlık 30 günden yeniyse yalnızca var olduğu günler sayılır;
        // yoksa yeni eklenen her alışkanlık haksız yere düşük görünürdü.
        let created = calendar.startOfDay(for: createdAt)
        let age = (calendar.dateComponents([.day], from: created, to: start).day ?? 0) + 1
        let window = max(1, min(Self.rateWindow, age))
        let skipped = Set(skippedDays.map { calendar.startOfDay(for: $0) })
        let windowDays = (0..<window).compactMap { calendar.date(byAdding: .day, value: -$0, to: start) }
        let done = windowDays.filter { days.contains($0) }.count
        // Beklenen gün sayısı: planlı olmayan ve bilerek atlanan günler sayılmaz;
        // haftalık hedefte haftada `times` gün beklenir.
        let expected: Double
        switch schedule {
        case .weekly(let times):
            expected = Double(windowDays.filter { !skipped.contains($0) }.count) * Double(times) / 7
        case .days:
            expected = Double(windowDays.filter { days.contains($0) || (schedule.isScheduled(on: $0, calendar: calendar) && !skipped.contains($0)) }.count)
        }
        completionRate = expected > 0 ? min(1, Double(done) / expected) : 0
        recentDays = (0..<Self.gridDays).reversed().map { offset in
            guard let day = calendar.date(byAdding: .day, value: -offset, to: start) else { return false }
            return days.contains(day)
        }
    }
}

extension HabitStats {
    init(habit: Habit, today: Date = Date()) {
        // Bırakma alışkanlığında bugünkü kaçamak seriyi hemen sıfırlar (Bugün ekranıyla aynı kural).
        let brokenToday = habit.kind == .quit && !HabitActions.isDone(habit, on: today)
        self.init(completedDays: habit.completedDays, createdAt: habit.createdAt, skippedDays: habit.skippedDays, schedule: habit.schedule, today: today, brokenToday: brokenToday)
    }
}
