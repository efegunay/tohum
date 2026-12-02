import AppIntents
import SwiftData
import WidgetKit

/// Widget'taki düğmeye dokununca çalışır: uygulamayı açmadan bugünü işaretler.
struct ToggleHabitIntent: AppIntent {
    static var title: LocalizedStringResource = "Alışkanlığı işaretle"

    @Parameter(title: "Alışkanlık")
    var habitID: String

    init() {}

    init(habitID: UUID) {
        self.habitID = habitID.uuidString
    }

    func perform() async throws -> some IntentResult {
        guard let uuid = UUID(uuidString: habitID) else { return .result() }
        let context = ModelContext(SharedStore.container)
        var descriptor = FetchDescriptor<Habit>(predicate: #Predicate { $0.id == uuid })
        descriptor.fetchLimit = 1
        // Arşivlenmiş alışkanlık eski bir widget'tan işaretlenmez.
        if let habit = try context.fetch(descriptor).first, !habit.isArchived {
            if habit.kind == .count, !HabitActions.isDone(habit) {
                // Sayılan alışkanlıkta her dokunuş bir artırır.
                HabitActions.increment(habit, in: context, source: .widget)
            } else if habit.kind != .quit {
                // Bırakma alışkanlığı widget'tan değiştirilmez: yanlışlıkla kaçamak kaydedilmesin.
                HabitActions.toggleToday(habit, in: context, source: .widget)
            }
        }
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}
