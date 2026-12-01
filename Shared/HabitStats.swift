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

    init(completedDays: Set<Date>, createdAt: Date, today: Date = Date(), calendar: Calendar = .current) {
        let days = Set(completedDays.map { calendar.startOfDay(for: $0) })
        let start = calendar.startOfDay(for: today)

        currentStreak = StreakCalculator.currentStreak(completedDays: days, today: today, calendar: calendar)
        longestStreak = StreakCalculator.longestStreak(completedDays: days, calendar: calendar)
        totalDays = days.count

        // Alışkanlık 30 günden yeniyse yalnızca var olduğu günler sayılır;
        // yoksa yeni eklenen her alışkanlık haksız yere düşük görünürdü.
        let created = calendar.startOfDay(for: createdAt)
        let age = (calendar.dateComponents([.day], from: created, to: start).day ?? 0) + 1
        let window = max(1, min(Self.rateWindow, age))
        let done = (0..<window).filter { offset in
            guard let day = calendar.date(byAdding: .day, value: -offset, to: start) else { return false }
            return days.contains(day)
        }.count
        completionRate = Double(done) / Double(window)

        recentDays = (0..<Self.gridDays).reversed().map { offset in
            guard let day = calendar.date(byAdding: .day, value: -offset, to: start) else { return false }
            return days.contains(day)
        }
    }
}

extension HabitStats {
    init(habit: Habit, today: Date = Date()) {
        self.init(completedDays: Set((habit.logs ?? []).map(\.day)), createdAt: habit.createdAt, today: today)
    }
}
