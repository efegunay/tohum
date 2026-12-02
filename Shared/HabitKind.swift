import Foundation

/// Alışkanlığın türü. Veritabanına `rawValue` yazılır.
enum HabitKind: String, CaseIterable, Identifiable {
    /// Günde bir kez işaretlenir.
    case check
    /// Gün içinde sayılır ("8 bardak su"); her dokunuş bir artırır, hedefe ulaşınca gün tamamlanır.
    case count
    /// Bırakılan bir şey ("sigara içmedim"): her gün kendiliğinden tutar, kaçamak olursa sayaç sıfırlanır.
    case quit

    var id: String { rawValue }
}

/// Günün bölümü. Bugün ekranı alışkanlıkları buna göre gruplar.
enum DayPart: String, CaseIterable, Identifiable {
    case morning, noon, evening

    var id: String { rawValue }

    var title: String {
        switch self {
        case .morning: String(localized: "Sabah")
        case .noon: String(localized: "Öğle")
        case .evening: String(localized: "Akşam")
        }
    }

    var symbol: String {
        switch self {
        case .morning: "sunrise"
        case .noon: "sun.max"
        case .evening: "moon.stars"
        }
    }
}

extension Habit {
    var kind: HabitKind {
        get { HabitKind(rawValue: kindRaw) ?? .check }
        set { kindRaw = newValue.rawValue }
    }

    /// nil: günün herhangi bir saati.
    var dayPart: DayPart? {
        get { DayPart(rawValue: dayPartRaw) }
        set { dayPartRaw = newValue?.rawValue ?? "" }
    }

    /// Sayılan alışkanlıkta bugüne kadar sayılan miktar.
    func countToday(now: Date = Date()) -> Double {
        let today = Calendar.current.startOfDay(for: now)
        return (logs ?? []).first { $0.localDay == today && !$0.isSkip && !$0.isSlip }?.value ?? 0
    }

    /// Bırakma alışkanlığında kaçamak olan günler.
    var slipDays: Set<Date> {
        Set((logs ?? []).filter(\.isSlip).map(\.localDay))
    }

    /// Bırakma alışkanlığında tutan günler: oluşturulduğu günden bugüne, kaçamak olmayan her gün.
    func cleanDays(today: Date = Date(), calendar: Calendar = .current) -> Set<Date> {
        let tz = calendar.timeZone
        let slips = Set(slipDays.map { DayNumber.number(of: $0, in: tz) })
        let first = DayNumber.number(of: createdAt, in: tz)
        let end = DayNumber.number(of: today, in: tz)
        // Çok eski bir tarih verilirse sonsuza gitmesin.
        guard first <= end else { return [] }
        let start = max(first, end - 20_000)
        var result: Set<Date> = []
        result.reserveCapacity(end - start + 1)
        for day in start...end where !slips.contains(day) {
            result.insert(DayNumber.start(of: day, calendar: calendar))
        }
        return result
    }
}

extension HabitLog {
    /// Sayılan alışkanlıkta hedefe henüz ulaşmamış günün ara kaydı.
    var isPartial: Bool { sourceRaw == LogSource.partial.rawValue }
    /// Bırakma alışkanlığında kaçamak.
    var isSlip: Bool { sourceRaw == LogSource.slip.rawValue }
    /// Günü "yapıldı" sayan kayıt mı?
    var isCompletion: Bool { !isSkip && !isPartial && !isSlip }
}
