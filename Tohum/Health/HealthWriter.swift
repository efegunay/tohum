import Foundation
import HealthKit

/// Tohum'un Sağlık'a yazdığı iki şey: biten odak oturumu (farkındalık dakikası)
/// ve günlükte seçilen ruh hali (Ruh Hali). İkisi de varsayılan olarak kapalıdır
/// ve kullanıcı ayrı ayrı açar. Tohum yalnızca kendi yazdığı kayıtları siler.
enum HealthWriter {
    /// Ayarlar bu cihaza özeldir (Sağlık izni de öyle).
    static let focusKey = "healthWriteFocus"
    static let moodKey = "healthWriteMood"
    static let uiTestStubArgument = "-uiTestingHealth"

    static var writesFocus: Bool { UserDefaults.standard.bool(forKey: focusKey) }
    static var writesMood: Bool { UserDefaults.standard.bool(forKey: moodKey) }

    private static let store = HKHealthStore()

    /// Gerçek Sağlık deposuna dokunulabilir mi? Testlerde hayır.
    static var isAvailable: Bool {
        SharedStore.currentMode == .cloud && HKHealthStore.isHealthDataAvailable()
    }

    /// Ayar ekranı testlerde de görünsün diye ayrı tutulur.
    static var showsSettings: Bool {
        isAvailable || ProcessInfo.processInfo.arguments.contains(uiTestStubArgument)
    }

    // MARK: Hesaplar (test edilir)

    /// Odak oturumunun Sağlık'a yazılacak aralığı: molalar hariç çalışılan süre, bitişe yaslanır.
    /// Bir dakikadan kısa oturumlar yazılmaz.
    static func mindfulInterval(endedAt: Date, actualMinutes: Int) -> DateInterval? {
        guard actualMinutes >= 1 else { return nil }
        return DateInterval(start: endedAt.addingTimeInterval(-Double(actualMinutes) * 60), end: endedAt)
    }

    /// Ruh halinin Sağlık'taki karşılığı: -1 (çok kötü) ile +1 (çok iyi) arası.
    static func valence(for mood: JournalMood) -> Double {
        switch mood {
        case .great: 1
        case .good: 0.5
        case .okay: 0
        case .low: -0.5
        case .bad: -1
        }
    }

    /// Ruh hali kaydının zamanı: bugünse şimdi, geçmiş bir günse o günün öğlesi.
    static func moodDate(forDay day: Date, now: Date = Date(), calendar: Calendar = .current) -> Date {
        if calendar.isDate(day, inSameDayAs: now) { return now }
        let start = calendar.startOfDay(for: day)
        return calendar.date(byAdding: .hour, value: 12, to: start) ?? start
    }

    // MARK: İzin

    /// Yazma iznini ister. İzin ekranı gösterilemediyse false döner.
    static func requestFocusAccess() async -> Bool {
        await requestShare([HKCategoryType(.mindfulSession)])
    }

    static func requestMoodAccess() async -> Bool {
        await requestShare([HKSampleType.stateOfMindType()])
    }

    /// Su ve kafein hızlı eklemeleri için yazma izni.
    static func requestIntakeAccess() async -> Bool {
        await requestShare([HKQuantityType(.dietaryWater), HKQuantityType(.dietaryCaffeine)])
    }

    private static func requestShare(_ types: Set<HKSampleType>) async -> Bool {
        guard isAvailable else { return false }
        do {
            try await store.requestAuthorization(toShare: types, read: [])
            return types.allSatisfy { store.authorizationStatus(for: $0) == .sharingAuthorized }
        } catch {
            return false
        }
    }

    // MARK: Yazma

    /// Biten odak oturumunu farkındalık dakikası olarak yazar.
    static func recordFocus(endedAt: Date, actualMinutes: Int) async {
        guard writesFocus, isAvailable,
              let interval = mindfulInterval(endedAt: endedAt, actualMinutes: actualMinutes) else { return }
        let sample = HKCategorySample(
            type: HKCategoryType(.mindfulSession),
            value: HKCategoryValue.notApplicable.rawValue,
            start: interval.start,
            end: interval.end
        )
        try? await store.save(sample)
    }

    /// Günün ruh halini yazar. Aynı güne daha önce yazdığı kaydı siler; böylece
    /// günlük yeniden kaydedildiğinde Sağlık'ta tek kayıt kalır. Ruh hali
    /// kaldırıldıysa (nil) yalnızca siler.
    static func recordMood(_ mood: JournalMood?, day: Date, now: Date = Date()) async {
        guard writesMood, isAvailable else { return }
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: day)
        guard let end = calendar.date(byAdding: .day, value: 1, to: start) else { return }
        let type = HKSampleType.stateOfMindType()
        let dayPredicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
        let ours = HKQuery.predicateForObjects(from: HKSource.default())
        _ = try? await store.deleteObjects(of: type, predicate: NSCompoundPredicate(andPredicateWithSubpredicates: [dayPredicate, ours]))

        guard let mood else { return }
        let sample = HKStateOfMind(
            date: moodDate(forDay: day, now: now),
            kind: .dailyMood,
            valence: valence(for: mood),
            labels: [],
            associations: []
        )
        try? await store.save(sample)
    }
}
