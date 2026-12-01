import Foundation

/// İstatistik ekranındaki haftalık özet ve Sağlık içgörülerinin hesapları.
/// Hepsi telefonda, eldeki kayıtlardan hesaplanır; hiçbir şey saklanmaz ya da gönderilmez.
enum InsightMath {
    /// Bir alışkanlığın hesap için gereken kısmı.
    struct HabitDays {
        var createdAt: Date
        var completedDays: Set<Date>
    }

    /// Günlere göre tamamlama oranı (0...1): o gün işaretlenen alışkanlıklar / o gün var olan alışkanlıklar.
    /// Hiç alışkanlığın olmadığı günler sonuçta yer almaz.
    static func completionByDay(
        habits: [HabitDays],
        days: Int,
        endingAt today: Date,
        includeToday: Bool,
        calendar: Calendar = .current
    ) -> [Date: Double] {
        let start = calendar.startOfDay(for: today)
        var result: [Date: Double] = [:]
        for offset in (includeToday ? 0 : 1)..<(days + (includeToday ? 0 : 1)) {
            guard let day = calendar.date(byAdding: .day, value: -offset, to: start) else { continue }
            let existing = habits.filter { calendar.startOfDay(for: $0.createdAt) <= day }
            guard !existing.isEmpty else { continue }
            let done = existing.filter { habit in habit.completedDays.contains { calendar.isDate($0, inSameDayAs: day) } }.count
            result[day] = Double(done) / Double(existing.count)
        }
        return result
    }

    /// "Şu kadar uyuduğun günlerde alışkanlıklarının şu kadarını tamamlıyorsun" karşılaştırması.
    struct Correlation: Equatable {
        var metric: HealthMetric
        var threshold: Double
        /// Eşiğe ulaşılan günlerdeki ortalama tamamlama oranı.
        var rateMet: Double
        /// Diğer günlerdeki ortalama tamamlama oranı.
        var rateOther: Double
        var daysMet: Int
        var daysOther: Int
    }

    /// Yalnızca anlamlı ve olumlu bir fark varsa sonuç döner: iki grupta da en az
    /// `minDays` gün olmalı ve eşiğe ulaşılan günler en az `minDifference` daha iyi olmalı.
    /// Az veriyle ya da küçük farkla kesin konuşmamak için.
    static func correlation(
        metric: HealthMetric,
        threshold: Double,
        completion: [Date: Double],
        values: [Date: Double],
        minDays: Int = 3,
        minDifference: Double = 0.1
    ) -> Correlation? {
        var met: [Double] = []
        var other: [Double] = []
        for (day, rate) in completion {
            guard let value = values[day] else { continue }
            if metric.isReached(value: value, target: threshold) { met.append(rate) } else { other.append(rate) }
        }
        guard met.count >= minDays, other.count >= minDays else { return nil }
        let rateMet = met.reduce(0, +) / Double(met.count)
        let rateOther = other.reduce(0, +) / Double(other.count)
        guard rateMet - rateOther >= minDifference else { return nil }
        return Correlation(metric: metric, threshold: threshold, rateMet: rateMet, rateOther: rateOther, daysMet: met.count, daysOther: other.count)
    }

    /// Son yedi günün özeti (bugün dahil).
    struct WeeklySummary: Equatable {
        /// Günlük tamamlama oranlarının ortalaması; hiç alışkanlık yoksa nil.
        var completionRate: Double?
        /// Hafta boyunca atılan toplam işaret.
        var marks: Int
        /// En iyi gün (oranı en yüksek, eşitlikte en yakın olan); hiç işaret yoksa nil.
        var bestDay: Date?
        var focusMinutes: Int
        var averageSleepHours: Double?
        var averageSteps: Double?
    }

    static func weeklySummary(
        habits: [HabitDays],
        focusMinutesByDay: [Date: Int],
        sleepHours: [Date: Double],
        steps: [Date: Double],
        today: Date,
        calendar: Calendar = .current
    ) -> WeeklySummary {
        let completion = completionByDay(habits: habits, days: 7, endingAt: today, includeToday: true, calendar: calendar)
        let week = Set((0..<7).compactMap { calendar.date(byAdding: .day, value: -$0, to: calendar.startOfDay(for: today)) })
        let marks = habits.reduce(0) { total, habit in
            total + Set(habit.completedDays.map { calendar.startOfDay(for: $0) }).intersection(week).count
        }
        let best = completion.filter { $0.value > 0 }.max { a, b in
            a.value == b.value ? a.key < b.key : a.value < b.value
        }?.key
        func average(_ values: [Date: Double]) -> Double? {
            let inWeek = values.filter { week.contains($0.key) && $0.value > 0 }.map(\.value)
            return inWeek.isEmpty ? nil : inWeek.reduce(0, +) / Double(inWeek.count)
        }
        return WeeklySummary(
            completionRate: completion.isEmpty ? nil : completion.values.reduce(0, +) / Double(completion.count),
            marks: marks,
            bestDay: best,
            focusMinutes: focusMinutesByDay.filter { week.contains($0.key) }.values.reduce(0, +),
            averageSleepHours: average(sleepHours),
            averageSteps: average(steps)
        )
    }
}
