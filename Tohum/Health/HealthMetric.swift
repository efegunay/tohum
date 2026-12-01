import Foundation
import HealthKit

/// Bir alışkanlığa bağlanabilen Sağlık verileri. Hepsi gün içinde toplanan değerlerdir.
enum HealthMetric: String, CaseIterable, Identifiable {
    case steps
    case exerciseMinutes
    case activeEnergy
    case distance
    case water

    var id: String { rawValue }

    var quantityIdentifier: HKQuantityTypeIdentifier {
        switch self {
        case .steps: .stepCount
        case .exerciseMinutes: .appleExerciseTime
        case .activeEnergy: .activeEnergyBurned
        case .distance: .distanceWalkingRunning
        case .water: .dietaryWater
        }
    }

    /// Veritabanında `Habit.healthKitTypeIdentifier` alanına yazılan değer.
    var typeIdentifier: String { quantityIdentifier.rawValue }

    init?(typeIdentifier: String?) {
        guard let typeIdentifier,
              let match = Self.allCases.first(where: { $0.typeIdentifier == typeIdentifier }) else { return nil }
        self = match
    }

    var hkUnit: HKUnit {
        switch self {
        case .steps: .count()
        case .exerciseMinutes: .minute()
        case .activeEnergy: .kilocalorie()
        case .distance: .meterUnit(with: .kilo)
        case .water: .liter()
        }
    }

    var title: String {
        switch self {
        case .steps: String(localized: "Adım")
        case .exerciseMinutes: String(localized: "Egzersiz süresi")
        case .activeEnergy: String(localized: "Aktif enerji")
        case .distance: String(localized: "Yürüme ve koşu mesafesi")
        case .water: String(localized: "Su")
        }
    }

    var unitLabel: String {
        switch self {
        case .steps: String(localized: "adım")
        case .exerciseMinutes: String(localized: "dk")
        case .activeEnergy: "kcal"
        case .distance: "km"
        case .water: "L"
        }
    }

    var defaultTarget: Double {
        switch self {
        case .steps: 8000
        case .exerciseMinutes: 30
        case .activeEnergy: 400
        case .distance: 5
        case .water: 2
        }
    }

    /// "8.000 adım" gibi miktar metni.
    func amountText(_ value: Double) -> String {
        let style = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(0...1))
        return "\(value.formatted(style)) \(unitLabel)"
    }

    /// "4.200 / 8.000 adım" gibi ilerleme metni.
    func progressText(value: Double, target: Double) -> String {
        let style = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(0...1))
        return "\(value.formatted(style)) / \(target.formatted(style)) \(unitLabel)"
    }

    /// Kullanıcının yazdığı hedefi sayıya çevirir. Virgül de nokta da kabul edilir.
    static func parseTarget(_ text: String) -> Double? {
        let cleaned = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard let value = Double(cleaned), value > 0, value.isFinite else { return nil }
        return value
    }
}
