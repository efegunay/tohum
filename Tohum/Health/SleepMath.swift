import Foundation
import HealthKit

/// Sağlık'taki uyku kayıtlarından "dün gece" özetini çıkarır.
///
/// Apple Watch varsa uyku evreleri (uykuda) kaydedilir. Yalnızca iPhone varsa,
/// Sağlık uygulamasındaki uyku programı açıkken "yatakta" kayıtları oluşur; o
/// durumda süre olarak yatakta geçen zaman kullanılır.
enum SleepMath {
    struct Interval: Equatable {
        var start: Date
        var end: Date
        /// true: uykuda, false: yatakta.
        var asleep: Bool
    }

    struct Night: Equatable {
        /// Uyku süresi (saat).
        var hours: Double
        /// Yatağa giriş zamanı.
        var bedtime: Date
    }

    /// Bir günün gecesi: önceki gün 18:00'den o gün 18:00'e kadar. Böylece gece
    /// yarısından önce başlayan uyku, uyanılan güne yazılır.
    static func window(for day: Date, calendar: Calendar = .current) -> DateInterval {
        let midnight = calendar.startOfDay(for: day)
        let start = calendar.date(byAdding: .hour, value: HealthMetric.bedtimeDayStartHour - 24, to: midnight) ?? midnight
        let end = calendar.date(byAdding: .hour, value: HealthMetric.bedtimeDayStartHour, to: midnight) ?? midnight
        return DateInterval(start: start, end: end)
    }

    /// Üst üste binen ya da arası `gap` saniyeden kısa olan aralıkları birleştirir.
    static func merged(_ intervals: [DateInterval], gap: TimeInterval = 0) -> [DateInterval] {
        var result: [DateInterval] = []
        for interval in intervals.sorted(by: { $0.start < $1.start }) {
            if let last = result.last, interval.start.timeIntervalSince(last.end) <= gap {
                result[result.count - 1] = DateInterval(start: last.start, end: max(last.end, interval.end))
            } else {
                result.append(interval)
            }
        }
        return result
    }

    static func night(from samples: [Interval], in window: DateInterval) -> Night? {
        // Pencerenin dışına taşan kısımlar kesilir.
        let clipped: [(interval: DateInterval, asleep: Bool)] = samples.compactMap { sample in
            guard sample.end > sample.start,
                  let part = DateInterval(start: sample.start, end: sample.end).intersection(with: window),
                  part.duration > 0 else { return nil }
            return (part, sample.asleep)
        }
        guard !clipped.isEmpty else { return nil }

        let asleep = clipped.filter(\.asleep).map(\.interval)
        // Farklı kaynaklar (telefon, saat) aynı zamanı iki kez yazabilir; birleştirilince tek sayılır.
        let counted = merged(asleep.isEmpty ? clipped.map(\.interval) : asleep)
        let seconds = counted.reduce(0) { $0 + $1.duration }

        // Yatış saati: en uzun kesintisiz bölümün başlangıcı (bir saatten kısa aralar kesinti sayılmaz).
        // Akşamüstü kısa bir şekerleme böylece yatış saati sayılmaz.
        let blocks = merged(clipped.map(\.interval), gap: 3600)
        guard let main = blocks.max(by: { $0.duration < $1.duration }) else { return nil }
        return Night(hours: seconds / 3600, bedtime: main.start)
    }

    /// Sağlık'taki uyku kayıtlarını hesapta kullanılan aralıklara çevirir. Uyanık geçen süre sayılmaz.
    static func intervals(from samples: [HKSample]) -> [Interval] {
        let asleepValues = Set(HKCategoryValueSleepAnalysis.allAsleepValues.map(\.rawValue))
        return samples.compactMap { sample in
            guard let category = sample as? HKCategorySample else { return nil }
            if asleepValues.contains(category.value) {
                return Interval(start: sample.startDate, end: sample.endDate, asleep: true)
            }
            if category.value == HKCategoryValueSleepAnalysis.inBed.rawValue {
                return Interval(start: sample.startDate, end: sample.endDate, asleep: false)
            }
            return nil
        }
    }
}
