import Foundation
import SwiftData

/// Süreli hedef: "30 günde 20 kez". Hesap kayıtlardan yapılır.
struct GoalProgress: Equatable {
    enum State: Equatable {
        case active, reached, expired
    }

    var target: Int
    var days: Int
    /// Hedef süresi içinde yapılan gün sayısı.
    var done: Int
    /// Bugün dahil kalan gün sayısı (süre dolduysa 0).
    var daysLeft: Int
    var state: State

    var fraction: Double { target > 0 ? min(1, Double(done) / Double(target)) : 0 }

    /// Hedef tanımlı değilse nil.
    static func make(
        target: Int,
        days: Int,
        startedAt: Date?,
        completedDays: Set<Date>,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> GoalProgress? {
        guard target > 0, days > 0, let startedAt else { return nil }
        let start = calendar.startOfDay(for: startedAt)
        let today = calendar.startOfDay(for: now)
        guard let end = calendar.date(byAdding: .day, value: days - 1, to: start) else { return nil }
        let done = completedDays.filter { $0 >= start && $0 <= end && $0 <= today }.count
        let left = max(0, (calendar.dateComponents([.day], from: today, to: end).day ?? 0) + 1)
        let state: State = done >= target ? .reached : (today > end ? .expired : .active)
        return GoalProgress(target: target, days: days, done: done, daysLeft: state == .active ? left : 0, state: state)
    }

    /// Hedefe yetişmek için kalan günlerde yeterli gün var mı?
    var isStillPossible: Bool {
        state == .reached || (state == .active && target - done <= daysLeft)
    }
}

extension Habit {
    var goal: GoalProgress? {
        GoalProgress.make(target: goalTarget, days: goalDays, startedAt: goalStartedAt, completedDays: completedDays)
    }

    func goal(now: Date, calendar: Calendar = .current) -> GoalProgress? {
        GoalProgress.make(target: goalTarget, days: goalDays, startedAt: goalStartedAt, completedDays: completedDays, now: now, calendar: calendar)
    }

    /// Yeni bir hedef başlatır (eski hedefin yerine geçer).
    func startGoal(target: Int, days: Int, now: Date = Date()) {
        goalTarget = target
        goalDays = days
        goalStartedAt = now
        goalReachedAt = nil
    }

    func clearGoal() {
        goalTarget = 0
        goalDays = 0
        goalStartedAt = nil
        goalReachedAt = nil
    }

    /// Hedefe yeni ulaşıldıysa rozet verir. Rozet verildiyse true döner.
    /// İşaret geri alınıp hedefin altına düşülürse rozet de geri alınır.
    @discardableResult
    func settleGoal(now: Date = Date(), calendar: Calendar = .current) -> Bool {
        guard let goal = goal(now: now, calendar: calendar) else { return false }
        if goal.state == .reached, goalReachedAt == nil {
            goalReachedAt = now
            badgeCount += 1
            return true
        }
        if goal.state != .reached, goalReachedAt != nil {
            goalReachedAt = nil
            badgeCount = max(0, badgeCount - 1)
        }
        return false
    }
}
