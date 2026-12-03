import Foundation
import SwiftData

/// Eski sürümdeki "Su iç" şablonu bardak sayan bir alışkanlıktı ve damla düğmesinden habersizdi.
/// O şablonla açılmış alışkanlıklar (damla simgeli, birimi bardak olan sayılan alışkanlıklar)
/// litre hedefli su alışkanlığına çevrilir: 8 bardak → 2 L. Geçmiş kayıtlar olduğu gibi kalır.
enum WaterHabitMigration {
    static let doneKey = "waterHabitMigrated"
    static let litersPerGlass = 0.25
    private static let glassUnits: Set<String> = ["bardak", "glass", "glasses"]

    static func isLegacyWaterHabit(_ habit: Habit) -> Bool {
        habit.kind == .count
            && habit.icon == "drop"
            && (habit.healthKitTypeIdentifier ?? "").isEmpty
            && glassUnits.contains(habit.unit.trimmingCharacters(in: .whitespaces).lowercased())
    }

    /// Çevrilen alışkanlık sayısını döndürür.
    @MainActor
    @discardableResult
    static func run(in context: ModelContext, defaults: UserDefaults = .standard) -> Int {
        guard !defaults.bool(forKey: doneKey) else { return 0 }
        defaults.set(true, forKey: doneKey)
        let habits = (try? context.fetch(FetchDescriptor<Habit>())) ?? []
        var converted = 0
        for habit in habits where isLegacyWaterHabit(habit) {
            let liters = (habit.targetValue * litersPerGlass * 4).rounded() / 4
            habit.kind = .check
            habit.healthKitTypeIdentifier = HealthMetric.water.typeIdentifier
            habit.targetValue = max(0.25, liters)
            habit.unit = ""
            converted += 1
        }
        if converted > 0 { try? context.save() }
        return converted
    }
}
