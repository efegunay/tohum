import AppIntents
import SwiftData
import SwiftUI
import WidgetKit

/// Denetim Merkezi, kilit ekranı ve Eylem Düğmesi için: seçilen alışkanlığı tek dokunuşla işaretler.
struct HabitControl: ControlWidget {
    nonisolated static let kind = "com.efegunay.tohum.habitControl"

    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: Self.kind, provider: Provider()) { value in
            ControlWidgetToggle(
                value.name,
                isOn: value.isDone,
                action: SetHabitDoneIntent(habitID: value.habitID)
            ) { isOn in
                Label(isOn ? "Tamamlandı" : "Bekliyor", systemImage: isOn ? "checkmark.circle.fill" : value.icon)
            }
            .tint(.green)
        }
        .displayName("Alışkanlığı işaretle")
        .description("Seçtiğin alışkanlığı tek dokunuşla işaretle.")
    }

    struct Value {
        var habitID: String
        var name: String
        var icon: String
        var isDone: Bool
    }

    struct Provider: AppIntentControlValueProvider {
        func previewValue(configuration: HabitControlConfiguration) -> Value {
            Value(habitID: "", name: configuration.habit?.name ?? String(localized: "Alışkanlık"), icon: configuration.habit?.icon ?? "leaf", isDone: false)
        }

        func currentValue(configuration: HabitControlConfiguration) async throws -> Value {
            let context = ModelContext(SharedStore.container)
            // Alışkanlık seçilmediyse listedeki ilk alışkanlık kullanılır.
            let habit = configuration.habit.flatMap { HabitIntentStore.habit(id: $0.id, in: context) }
                ?? HabitActions.activeHabits(in: context).first
            guard let habit else {
                return Value(habitID: "", name: String(localized: "Alışkanlık"), icon: "leaf", isDone: false)
            }
            return Value(habitID: habit.id.uuidString, name: habit.name, icon: habit.icon, isDone: HabitActions.isDone(habit))
        }
    }
}

struct HabitControlConfiguration: ControlConfigurationIntent {
    static var title: LocalizedStringResource = "Alışkanlık seç"

    @Parameter(title: "Alışkanlık")
    var habit: HabitEntity?
}

/// Denetimin açık/kapalı durumunu veritabanına yazar.
struct SetHabitDoneIntent: SetValueIntent {
    static var title: LocalizedStringResource = "Alışkanlığı işaretle"

    @Parameter(title: "Alışkanlık")
    var habitID: String

    @Parameter(title: "Tamamlandı")
    var value: Bool

    init() {}

    init(habitID: String) {
        self.habitID = habitID
    }

    func perform() async throws -> some IntentResult {
        guard let uuid = UUID(uuidString: habitID) else { return .result() }
        let context = ModelContext(SharedStore.container)
        if let habit = HabitIntentStore.habit(id: uuid, in: context), habit.kind != .quit, HabitActions.isDone(habit) != value {
            HabitActions.toggleToday(habit, in: context, source: .widget)
        }
        WidgetCenter.shared.reloadAllTimelines()
        ControlCenter.shared.reloadControls(ofKind: HabitControl.kind)
        return .result()
    }
}
