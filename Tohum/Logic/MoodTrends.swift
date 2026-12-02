import Foundation

/// Aylık ruh hali grafiğinde ruh halinin yanında gösterilen veri.
enum MoodCompanion: String, CaseIterable, Identifiable {
    case sleep
    case steps
    case focus

    var id: String { rawValue }

    var title: String {
        switch self {
        case .sleep: String(localized: "Uyku")
        case .steps: String(localized: "Adım")
        case .focus: String(localized: "Odak")
        }
    }

    /// Sağlık'tan okunan veri; odak süresi Tohum'un kendi kayıtlarından gelir.
    var metric: HealthMetric? {
        switch self {
        case .sleep: .sleepHours
        case .steps: .steps
        case .focus: nil
        }
    }

    /// "7,4 saat", "8.200 adım" ya da "45 dk".
    func text(_ value: Double) -> String {
        switch self {
        case .sleep:
            let hours = value.formatted(.number.precision(.fractionLength(0...1)))
            return String(localized: "\(hours) saat")
        case .steps:
            return String(localized: "\(Int(value.rounded())) adım")
        case .focus:
            return String(localized: "\(Int(value.rounded())) dk")
        }
    }
}

/// Aylık ruh hali grafiğinin hesapları. Hepsi telefonda yapılır.
enum MoodTrends {
    /// Ruh halinin grafikteki yüksekliği: 1 (kötü) ile 5 (harika) arası.
    static func score(_ mood: JournalMood) -> Int {
        switch mood {
        case .great: 5
        case .good: 4
        case .okay: 3
        case .low: 2
        case .bad: 1
        }
    }

    static func mood(forScore score: Int) -> JournalMood? {
        JournalMood.allCases.first { self.score($0) == score }
    }

    /// `DateInterval.contains` bitiş anını da içeri sayar; ayın bitişi sonraki ayın ilk günü
    /// olduğundan o gün yanlışlıkla bu aya girerdi. Burada bitiş dışarıda kalır.
    private static func contains(_ interval: DateInterval, _ day: Date) -> Bool {
        day >= interval.start && day < interval.end
    }

    struct Point: Identifiable, Equatable {
        var day: Date
        var score: Int
        var id: Date { day }
    }

    /// Ayın ruh hali işaretlenmiş günleri, tarihe göre sıralı.
    static func points(moods: [Date: JournalMood], month: Date, calendar: Calendar = .current) -> [Point] {
        guard let interval = calendar.dateInterval(of: .month, for: month) else { return [] }
        return moods
            .filter { contains(interval, $0.key) }
            .map { Point(day: $0.key, score: score($0.value)) }
            .sorted { $0.day < $1.day }
    }

    /// Ayın başından bugüne kadar okunması gereken gün sayısı (Sağlık geçmişi bugünden geriye okunur).
    static func daysBack(toCover month: Date, now: Date, calendar: Calendar = .current) -> Int {
        guard let interval = calendar.dateInterval(of: .month, for: month) else { return 0 }
        let today = calendar.startOfDay(for: now)
        guard interval.start <= today else { return 0 }
        return (calendar.dateComponents([.day], from: interval.start, to: today).day ?? 0) + 1
    }

    /// Odak oturumlarının günlere göre toplam dakikası.
    static func focusMinutes(sessions: [(start: Date, minutes: Int)], calendar: Calendar = .current) -> [Date: Double] {
        var result: [Date: Double] = [:]
        for session in sessions where session.minutes > 0 {
            result[calendar.startOfDay(for: session.start), default: 0] += Double(session.minutes)
        }
        return result
    }

    /// Yalnızca ayın günlerine ait değerler.
    static func values(_ values: [Date: Double], in month: Date, calendar: Calendar = .current) -> [Point2] {
        guard let interval = calendar.dateInterval(of: .month, for: month) else { return [] }
        return values
            .filter { contains(interval, $0.key) && $0.value > 0 }
            .map { Point2(day: $0.key, value: $0.value) }
            .sorted { $0.day < $1.day }
    }

    struct Point2: Identifiable, Equatable {
        var day: Date
        var value: Double
        var id: Date { day }
    }

    /// İyi hissedilen günlerle keyifsiz günlerin ortalaması.
    struct Comparison: Equatable {
        var goodAverage: Double
        var lowAverage: Double
        var goodDays: Int
        var lowDays: Int
    }

    /// İyi (iyi, harika) ve keyifsiz (keyifsiz, kötü) günlerde verinin ortalaması.
    /// İki grupta da en az `minDays` gün yoksa sonuç dönmez; az veriyle kesin konuşmamak için.
    static func comparison(
        moods: [Date: JournalMood],
        values: [Date: Double],
        month: Date,
        minDays: Int = 2,
        calendar: Calendar = .current
    ) -> Comparison? {
        guard let interval = calendar.dateInterval(of: .month, for: month) else { return nil }
        var good: [Double] = []
        var low: [Double] = []
        for (day, mood) in moods where contains(interval, day) {
            guard let value = values[day] else { continue }
            let score = score(mood)
            if score >= 4 { good.append(value) } else if score <= 2 { low.append(value) }
        }
        guard good.count >= minDays, low.count >= minDays else { return nil }
        return Comparison(
            goodAverage: good.reduce(0, +) / Double(good.count),
            lowAverage: low.reduce(0, +) / Double(low.count),
            goodDays: good.count,
            lowDays: low.count
        )
    }
}
