import Foundation

/// İşaretler günün başlangıç anı olarak saklanır (o anki saat diliminde gece yarısı).
/// Saat dilimi değişince (yolculuk) eski gece yarıları yeni dilimde bir önceki günün akşamına
/// düşer; işaretler bir gün kayar ve sahte seri oluşur. Okurken her kayıt, saklandığı
/// takvim gününe göre şimdiki dilimin gece yarısına çevrilir. Kayıtlar yeniden yazılmaz,
/// iCloud'a fazladan yük binmez.
enum LocalDay {
    private static let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    /// `date` bir günün başlangıcı olarak saklanmışsa (hangi dilimde olursa olsun)
    /// o takvim gününün şimdiki dilimdeki başlangıcını döndürür.
    static func normalize(_ date: Date, calendar: Calendar = .current) -> Date {
        // Hızlı yol: zaten bu dilimde gece yarısı (neredeyse her kayıt).
        let offset = Double(calendar.timeZone.secondsFromGMT(for: date))
        let local = date.timeIntervalSinceReferenceDate + offset
        if local.truncatingRemainder(dividingBy: 86_400) == 0 { return date }
        let start = calendar.startOfDay(for: date)
        if start == date { return date }
        // Başka bir dilimin gece yarısı: UTC-12…UTC+12 arasındaki her dilimde gece yarısına
        // 12 saat eklemek, UTC'de aynı takvim gününe düşer.
        let parts = utc.dateComponents([.year, .month, .day], from: date.addingTimeInterval(12 * 3_600))
        guard let day = calendar.date(from: parts) else { return start }
        return calendar.startOfDay(for: day)
    }
}

extension HabitLog {
    /// Kaydın ait olduğu gün, şimdiki saat diliminin gece yarısı olarak.
    var localDay: Date { LocalDay.normalize(day) }
}

/// Takvim günleri tamsayı olarak (2001-01-01'den beri geçen gün). Seri hesaplarında
/// her adımda `Calendar` çağırmak binlerce günlük geçmişte saniyeler sürüyordu.
enum DayNumber {
    /// `date` anının verilen dilimdeki takvim günü.
    static func number(of date: Date, in timeZone: TimeZone) -> Int {
        let local = date.timeIntervalSinceReferenceDate + Double(timeZone.secondsFromGMT(for: date))
        return Int((local / 86_400).rounded(.down))
    }

    /// Günün o dilimdeki başlangıcı (`Calendar.startOfDay` ile aynı sonuç).
    static func start(of number: Int, calendar: Calendar) -> Date {
        let utcMidnight = Double(number) * 86_400
        let tz = calendar.timeZone
        var guess = Date(timeIntervalSinceReferenceDate: utcMidnight - Double(tz.secondsFromGMT(for: Date(timeIntervalSinceReferenceDate: utcMidnight))))
        let corrected = Date(timeIntervalSinceReferenceDate: utcMidnight - Double(tz.secondsFromGMT(for: guess)))
        if corrected != guess { guess = corrected }
        // Gece yarısında yaz saati geçişi olan günlerde gün 00:00'da başlamaz.
        if Self.number(of: guess, in: tz) != number {
            return calendar.startOfDay(for: Date(timeIntervalSinceReferenceDate: utcMidnight - Double(tz.secondsFromGMT(for: guess)) + 43_200))
        }
        return guess
    }

    /// `Calendar` hafta günü numarası (1 = Pazar ... 7 = Cumartesi). 2001-01-01 pazartesiydi.
    static func weekday(of number: Int) -> Int {
        ((number + 1) % 7 + 7) % 7 + 1
    }
}

extension HabitSchedule {
    func isScheduled(dayNumber: Int) -> Bool {
        switch self {
        case .days(let weekdays):
            return weekdays.isEmpty || weekdays.contains(DayNumber.weekday(of: dayNumber))
        case .weekly:
            return true
        }
    }
}
