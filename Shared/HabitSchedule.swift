import Foundation

/// Bir alışkanlığın ne sıklıkla yapılacağı.
enum HabitSchedule: Equatable {
    /// Belirli günlerde. `weekdays` boşsa her gün. Günler `Calendar` numaralarıdır (1 = Pazar ... 7 = Cumartesi).
    case days(weekdays: Set<Int>)
    /// Haftada `times` kez, hangi gün olduğu fark etmez.
    case weekly(times: Int)

    static let everyDay = HabitSchedule.days(weekdays: [])

    var isWeekly: Bool {
        if case .weekly = self { return true }
        return false
    }

    /// O gün planlı mı? Haftalık hedefte her gün uygundur.
    func isScheduled(on day: Date, calendar: Calendar = .current) -> Bool {
        switch self {
        case .days(let weekdays):
            return weekdays.isEmpty || weekdays.contains(calendar.component(.weekday, from: day))
        case .weekly:
            return true
        }
    }

    // MARK: Gün maskesi (veritabanında tek sayı olarak durur)

    static func mask(for weekdays: Set<Int>) -> Int {
        // Yedi günün hepsi seçiliyse "her gün" demektir.
        let valid = weekdays.filter { (1...7).contains($0) }
        guard valid.count < 7 else { return 0 }
        return valid.reduce(0) { $0 | (1 << ($1 - 1)) }
    }

    static func weekdays(fromMask mask: Int) -> Set<Int> {
        Set((1...7).filter { mask & (1 << ($0 - 1)) != 0 })
    }
}

extension Habit {
    var schedule: HabitSchedule {
        if frequency == .timesPerWeek, (1...6).contains(timesPerWeek) {
            return .weekly(times: timesPerWeek)
        }
        return .days(weekdays: HabitSchedule.weekdays(fromMask: weekdaysMask))
    }

    /// Yapıldı olarak işaretlenen günler ("atlandı" kayıtları hariç).
    var completedDays: Set<Date> {
        if kind == .quit { return cleanDays() }
        return Set((logs ?? []).filter(\.isCompletion).map(\.localDay))
    }

    /// Seriyi bozmadan atlanan günler (hastalık, tatil).
    var skippedDays: Set<Date> {
        Set((logs ?? []).filter(\.isSkip).map(\.localDay))
    }

    var currentStreak: Int {
        // Bırakma alışkanlığında bugünkü kaçamak sayacı hemen sıfırlar (gün sonunu beklemez).
        if kind == .quit, !HabitActions.isDone(self) { return 0 }
        return StreakCalculator.currentStreak(completedDays: completedDays, skippedDays: skippedDays, schedule: schedule)
    }

    /// Bu hafta kaç kez yapıldı (haftalık hedefler için).
    func completionsThisWeek(now: Date = Date(), calendar: Calendar = .current) -> Int {
        guard let week = calendar.dateInterval(of: .weekOfYear, for: now) else { return 0 }
        return completedDays.filter { week.contains($0) }.count
    }
}

extension HabitLog {
    var isSkip: Bool { sourceRaw == LogSource.skipped.rawValue }
}
