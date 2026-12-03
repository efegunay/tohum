import Foundation
import HealthKit

/// Bir alışkanlığa bağlanabilen Sağlık verileri.
enum HealthMetric: String, CaseIterable, Identifiable {
    case steps
    case exerciseMinutes
    case activeEnergy
    case distance
    case water
    /// Dün geceki uyku süresi (saat).
    case sleepHours
    /// Dün gece yatağa giriş saati; hedef saatten önce yatıldıysa tutar.
    case bedtime
    /// Bugün kaydedilen antrenman sayısı.
    case workoutCount
    /// Bugün kaydedilen antrenmanların toplam süresi (dakika).
    case workoutMinutes

    var id: String { rawValue }

    /// Gün içinde toplanan sayısal veriler için Sağlık türü ve birimi.
    var quantity: (identifier: HKQuantityTypeIdentifier, unit: HKUnit)? {
        switch self {
        case .steps: (.stepCount, .count())
        case .exerciseMinutes: (.appleExerciseTime, .minute())
        case .activeEnergy: (.activeEnergyBurned, .kilocalorie())
        case .distance: (.distanceWalkingRunning, .meterUnit(with: .kilo))
        case .water: (.dietaryWater, .liter())
        case .sleepHours, .bedtime, .workoutCount, .workoutMinutes: nil
        }
    }

    /// Okuma izni istenen ve arka planda dinlenen Sağlık türü.
    var sampleType: HKSampleType {
        if let quantity { return HKQuantityType(quantity.identifier) }
        switch self {
        case .sleepHours, .bedtime: return HKCategoryType(.sleepAnalysis)
        default: return HKObjectType.workoutType()
        }
    }

    /// Veritabanında `Habit.healthKitTypeIdentifier` alanına yazılan değer.
    var typeIdentifier: String {
        if let quantity { return quantity.identifier.rawValue }
        switch self {
        case .sleepHours: return HKCategoryTypeIdentifier.sleepAnalysis.rawValue
        case .bedtime: return "tohum.bedtime"
        case .workoutCount: return "tohum.workoutCount"
        default: return "tohum.workoutMinutes"
        }
    }

    init?(typeIdentifier: String?) {
        guard let typeIdentifier,
              let match = Self.allCases.first(where: { $0.typeIdentifier == typeIdentifier }) else { return nil }
        self = match
    }

    /// Yatış saatinde küçük değer daha iyidir; diğerlerinde hedefe ulaşmak ya da geçmek gerekir.
    var lowerIsBetter: Bool { self == .bedtime }

    /// Hedef bir saat olarak mı (ör. 00:00) seçilir?
    var targetIsClockTime: Bool { self == .bedtime }

    func isReached(value: Double, target: Double) -> Bool {
        guard target > 0 else { return false }
        return lowerIsBetter ? value <= target : value >= target
    }

    var title: String {
        switch self {
        case .steps: String(localized: "Adım")
        case .exerciseMinutes: String(localized: "Hareket")
        case .activeEnergy: String(localized: "Aktif enerji")
        case .distance: String(localized: "Yürüme ve koşu mesafesi")
        case .water: String(localized: "Su")
        case .sleepHours: String(localized: "Uyku süresi")
        case .bedtime: String(localized: "Yatış saati")
        case .workoutCount: String(localized: "Antrenman")
        case .workoutMinutes: String(localized: "Antrenman süresi")
        }
    }

    var unitLabel: String {
        switch self {
        case .steps: String(localized: "adım")
        case .exerciseMinutes, .workoutMinutes: String(localized: "dk")
        case .activeEnergy: "kcal"
        case .distance: "km"
        case .water: "L"
        case .sleepHours: String(localized: "saat")
        case .bedtime: ""
        case .workoutCount: String(localized: "antrenman")
        }
    }

    var defaultTarget: Double {
        switch self {
        case .steps: 8000
        case .exerciseMinutes: 30
        case .activeEnergy: 400
        case .distance: 5
        case .water: 2
        case .sleepHours: 7
        case .bedtime: Self.bedtimeValue(hour: 0, minute: 0)
        case .workoutCount: 1
        case .workoutMinutes: 30
        }
    }

    // MARK: Yatış saati

    /// Yatış saati, akşam 18:00'den itibaren geçen saat olarak tutulur (23:30 → 5,5; 00:00 → 6).
    /// Böylece gece yarısından sonraki saatler, öncekilerden büyük olur ve karşılaştırılabilir.
    static let bedtimeDayStartHour = 18

    static func bedtimeValue(hour: Int, minute: Int) -> Double {
        let hours = Double(hour) + Double(minute) / 60
        let shifted = hours - Double(bedtimeDayStartHour)
        return shifted <= 0 ? shifted + 24 : shifted
    }

    static func bedtimeValue(for date: Date, calendar: Calendar = .current) -> Double {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return bedtimeValue(hour: parts.hour ?? 0, minute: parts.minute ?? 0)
    }

    /// `bedtimeValue` değerini saat ve dakikaya geri çevirir.
    static func clock(fromBedtimeValue value: Double) -> (hour: Int, minute: Int) {
        let totalMinutes = Int((value * 60).rounded()) + bedtimeDayStartHour * 60
        return ((totalMinutes / 60) % 24, totalMinutes % 60)
    }

    static func clockText(fromBedtimeValue value: Double) -> String {
        let clock = clock(fromBedtimeValue: value)
        return String(format: "%02d:%02d", clock.hour, clock.minute)
    }

    // MARK: Metinler

    /// "8.000 adım" ya da "00:00" gibi miktar metni.
    func amountText(_ value: Double) -> String {
        if targetIsClockTime { return Self.clockText(fromBedtimeValue: value) }
        let style = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(0...1))
        return "\(value.formatted(style)) \(unitLabel)"
    }

    /// "4.200 / 8.000 adım" gibi ilerleme metni. Değer henüz yoksa yalnızca hedef gösterilir.
    func progressText(value: Double?, target: Double) -> String {
        if targetIsClockTime {
            let targetText = Self.clockText(fromBedtimeValue: target)
            guard let value else { return String(localized: "Hedef \(targetText)") }
            return "\(Self.clockText(fromBedtimeValue: value)) / \(targetText)"
        }
        let style = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(0...1))
        return "\((value ?? 0).formatted(style)) / \(target.formatted(style)) \(unitLabel)"
    }

    /// Kullanıcının yazdığı hedefi sayıya çevirir. Virgül de nokta da kabul edilir.
    static func parseTarget(_ text: String) -> Double? {
        let cleaned = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard let value = Double(cleaned), value > 0, value.isFinite else { return nil }
        return value
    }
}

/// Formda sunulan Sağlık seçenekleri. Eski sürümlerin dokuz verisi dört seçenekte toplanır;
/// veritabanındaki kimlikler değişmez, böylece var olan alışkanlıklar olduğu gibi çalışır.
/// Su burada yoktur: su alışkanlığı damla düğmesiyle ilerler (bkz. `HealthSync.waterToday`).
/// Aktif enerji yeni alışkanlıklara sunulmaz; ona bağlı eski alışkanlık düzenlenirken görünür.
enum HealthChoice: String, CaseIterable, Identifiable {
    case steps, move, workout, sleep

    var id: String { rawValue }

    var title: String {
        switch self {
        case .steps: String(localized: "Adım")
        case .move: String(localized: "Hareket")
        case .workout: String(localized: "Antrenman")
        case .sleep: String(localized: "Uyku")
        }
    }

    /// Seçeneğin içindeki ölçüler; ilki varsayılandır.
    var metrics: [HealthMetric] {
        switch self {
        case .steps: [.steps, .distance]
        case .move: [.exerciseMinutes]
        case .workout: [.workoutCount, .workoutMinutes]
        case .sleep: [.sleepHours, .bedtime]
        }
    }

    init?(metric: HealthMetric) {
        guard let match = Self.allCases.first(where: { $0.metrics.contains(metric) }) else { return nil }
        self = match
    }

    /// Ölçü seçicisinde görünen kısa ad.
    static func variantTitle(_ metric: HealthMetric) -> String {
        switch metric {
        case .steps: String(localized: "Adım sayısı")
        case .distance: String(localized: "Mesafe (km)")
        case .workoutCount: String(localized: "Sayı")
        case .workoutMinutes: String(localized: "Süre")
        case .sleepHours: String(localized: "Uyku süresi")
        case .bedtime: String(localized: "Yatış saati")
        default: metric.title
        }
    }
}
