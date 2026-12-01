import Foundation

/// Antrenman alışkanlığını belirli bir türe ve günün belirli bir saat aralığına
/// sınırlar ("sabah yürüyüşü": yürüyüş, 05:00 - 11:00).
struct WorkoutFilter: Equatable {
    /// Sağlık'taki antrenman türü numarası (HKWorkoutActivityType). nil: her tür.
    var activityType: UInt?
    /// Gece yarısından itibaren dakika. İkisi de doluysa antrenmanın başlangıcı bu aralıkta olmalı.
    var startMinute: Int?
    var endMinute: Int?

    static let none = WorkoutFilter()

    var isEmpty: Bool { activityType == nil && (startMinute == nil || endMinute == nil) }

    func matches(activityType type: UInt, start: Date, calendar: Calendar = .current) -> Bool {
        if let activityType, activityType != type { return false }
        guard let startMinute, let endMinute else { return true }
        let parts = calendar.dateComponents([.hour, .minute], from: start)
        let minute = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        if startMinute <= endMinute { return minute >= startMinute && minute <= endMinute }
        // Gece yarısını aşan aralık (ör. 22:00 - 02:00).
        return minute >= startMinute || minute <= endMinute
    }
}

/// Formda seçilebilen antrenman türleri. Numaralar HKWorkoutActivityType değerleridir.
enum WorkoutKind: UInt, CaseIterable, Identifiable {
    case walking = 52
    case running = 37
    case cycling = 13
    case swimming = 46
    case hiking = 24
    case yoga = 57
    case strength = 50
    case hiit = 63

    var id: UInt { rawValue }

    var title: String {
        switch self {
        case .walking: String(localized: "Yürüyüş")
        case .running: String(localized: "Koşu")
        case .cycling: String(localized: "Bisiklet")
        case .swimming: String(localized: "Yüzme")
        case .hiking: String(localized: "Doğa yürüyüşü")
        case .yoga: String(localized: "Yoga")
        case .strength: String(localized: "Kuvvet antrenmanı")
        case .hiit: String(localized: "Yüksek tempolu antrenman")
        }
    }

    var symbol: String {
        switch self {
        case .walking: "figure.walk"
        case .running: "figure.run"
        case .cycling: "figure.outdoor.cycle"
        case .swimming: "figure.pool.swim"
        case .hiking: "figure.hiking"
        case .yoga: "figure.yoga"
        case .strength: "dumbbell"
        case .hiit: "figure.highintensity.intervaltraining"
        }
    }
}

extension Habit {
    var workoutFilter: WorkoutFilter {
        WorkoutFilter(
            activityType: workoutTypeRaw > 0 ? UInt(workoutTypeRaw) : nil,
            startMinute: windowStartMinute >= 0 ? windowStartMinute : nil,
            endMinute: windowEndMinute >= 0 ? windowEndMinute : nil
        )
    }

    var workoutKind: WorkoutKind? {
        workoutTypeRaw > 0 ? WorkoutKind(rawValue: UInt(workoutTypeRaw)) : nil
    }
}
