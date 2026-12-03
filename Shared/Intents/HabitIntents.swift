import AppIntents
import Foundation
import SwiftData
import WidgetKit

/// "Tohum'da su içmeyi işaretle": alışkanlığı bugün için yapıldı olarak işaretler.
/// Zaten işaretliyse dokunmaz (aynı komutu iki kez söylemek işareti kaldırmasın).
struct MarkHabitIntent: AppIntent {
    static var title: LocalizedStringResource = "Alışkanlığı tamamla"
    static var description = IntentDescription("Seçtiğin alışkanlığı bugün için tamamlandı olarak işaretler.")
    static var openAppWhenRun = false

    @Parameter(title: "Alışkanlık")
    var habit: HabitEntity

    init() {}

    init(habit: HabitEntity) {
        self.habit = habit
    }

    static var parameterSummary: some ParameterSummary {
        Summary("\(\.$habit) alışkanlığını tamamla")
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard AppModules.isOn(.siri) else { return .result(dialog: SiriModule.offDialog) }
        let context = ModelContext(SharedStore.container)
        guard let found = HabitIntentStore.habit(id: habit.id, in: context) else {
            return .result(dialog: "Bu alışkanlığı bulamadım.")
        }
        if HabitActions.isDone(found) {
            return .result(dialog: "\(found.name) bugün zaten tamamlanmış.")
        }
        if found.kind == .count {
            let count = HabitActions.increment(found, in: context, source: .widget)
            WidgetCenter.shared.reloadAllTimelines()
            let progress = "\(HabitCountFormat.text(count)) / \(HabitCountFormat.text(found.targetValue))"
            if HabitActions.isDone(found) {
                return .result(dialog: "\(found.name) tamamlandı: \(progress).")
            }
            return .result(dialog: "\(found.name): \(progress).")
        }
        HabitActions.toggleToday(found, in: context, source: .widget)
        WidgetCenter.shared.reloadAllTimelines()
        return .result(dialog: "\(found.name) tamamlandı. Serin \(found.currentStreak).")
    }
}

/// "Tohum'da bugün ne kaldı": bugün henüz yapılmamış alışkanlıkları söyler.
struct RemainingHabitsIntent: AppIntent {
    static var title: LocalizedStringResource = "Bugün kalan alışkanlıklar"
    static var description = IntentDescription("Bugün henüz tamamlamadığın alışkanlıkları söyler.")
    static var openAppWhenRun = false

    func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<[String]> {
        guard AppModules.isOn(.siri) else { return .result(value: [], dialog: SiriModule.offDialog) }
        let habits = HabitIntentStore.activeHabits()
        let remaining = Self.remaining(habits).map(\.name)
        if habits.isEmpty {
            return .result(value: [], dialog: "Henüz alışkanlığın yok.")
        }
        if remaining.isEmpty {
            return .result(value: [], dialog: "Bugünkü alışkanlıklarının hepsi tamam.")
        }
        let list = remaining.formatted(.list(type: .and))
        return .result(value: remaining, dialog: "Bugün kalanlar: \(list).")
    }

    /// Bugün planlı olup henüz yapılmamış ve atlanmamış alışkanlıklar.
    static func remaining(_ habits: [Habit], now: Date = Date()) -> [Habit] {
        habits.filter { habit in
            // Bırakma alışkanlığı "yapılacak iş" değildir; kaçamak olsa da listeye girmez.
            guard habit.kind != .quit, !HabitActions.isDone(habit, on: now), !HabitActions.isSkipped(habit, on: now) else { return false }
            if case .weekly(let times) = habit.schedule {
                return habit.completionsThisWeek(now: now) < times
            }
            return habit.schedule.isScheduled(on: now)
        }
    }
}

/// Sayım metinleri: "3" ya da "1,5".
enum HabitCountFormat {
    static func text(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...1)))
    }
}

/// Siri ve Kısayollar modülü kapalıyken komutlar bir şey yapmaz, nasıl açılacağını söyler.
enum SiriModule {
    static var offDialog: IntentDialog {
        "Siri komutları kapalı. Tohum'da Bugün ekranındaki Modüller'den açabilirsin."
    }
}
