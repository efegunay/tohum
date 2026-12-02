import WidgetKit
import SwiftUI
import SwiftData
import AppIntents

// MARK: Tek alışkanlık

/// Widget eklenirken hangi alışkanlığın gösterileceği seçilir.
struct SingleHabitConfiguration: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Alışkanlık seç"
    static var description = IntentDescription("Widget'ta gösterilecek alışkanlık.")

    @Parameter(title: "Alışkanlık")
    var habit: HabitEntity?
}

struct SingleHabitEntry: TimelineEntry {
    let date: Date
    let habit: HabitSnapshot?

    static let sample = SingleHabitEntry(
        date: Date(),
        habit: HabitSnapshot(id: UUID(), name: "Su iç", icon: "drop", isDone: false, streak: 5, progress: "3/8")
    )
}

struct SingleHabitProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> SingleHabitEntry { .sample }

    func snapshot(for configuration: SingleHabitConfiguration, in context: Context) async -> SingleHabitEntry {
        context.isPreview ? .sample : load(configuration)
    }

    func timeline(for configuration: SingleHabitConfiguration, in context: Context) async -> Timeline<SingleHabitEntry> {
        let calendar = Calendar.current
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: Date())) ?? Date().addingTimeInterval(3600)
        return Timeline(entries: [load(configuration)], policy: .after(tomorrow))
    }

    private func load(_ configuration: SingleHabitConfiguration) -> SingleHabitEntry {
        let context = ModelContext(SharedStore.container)
        // Alışkanlık seçilmediyse listedeki ilk alışkanlık gösterilir.
        // Seçilen alışkanlık arşivlendiyse de ilk etkin alışkanlığa düşülür.
        let chosen = configuration.habit.flatMap { HabitIntentStore.habit(id: $0.id, in: context) }
        let habit = chosen.flatMap { $0.isArchived ? nil : $0 }
            ?? HabitActions.activeHabits(in: context).first
        return SingleHabitEntry(date: Date(), habit: habit.map { HabitSnapshot($0) })
    }
}

/// Tek bir alışkanlık: büyük düğmeyle işaretle ya da "+1" ekle. Ana ekran, StandBy ve kilit ekranı.
struct SingleHabitWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "SingleHabitWidget", intent: SingleHabitConfiguration.self, provider: SingleHabitProvider()) { entry in
            SingleHabitWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Tek alışkanlık")
        .description("Seçtiğin alışkanlığı tek dokunuşla işaretle ya da bir artır.")
        .supportedFamilies([.systemSmall, .accessoryCircular, .accessoryRectangular])
    }
}

struct SingleHabitWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SingleHabitEntry

    var body: some View {
        if let habit = entry.habit {
            switch family {
            case .accessoryCircular: circular(habit)
            case .accessoryRectangular: rectangular(habit)
            default: small(habit)
            }
        } else {
            Text("Uygulamadan alışkanlık ekle")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }

    private func small(_ habit: HabitSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: habit.icon)
                    .font(.title3)
                    .foregroundStyle(.green)
                Spacer()
                if habit.streak > 0 {
                    Label {
                        Text(verbatim: "\(habit.streak)")
                    } icon: {
                        Image(systemName: "flame.fill")
                    }
                    .font(.caption)
                    .foregroundStyle(.orange)
                }
            }
            Text(verbatim: habit.name)
                .font(.headline)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 0)
            Button(intent: ToggleHabitIntent(habitID: habit.id)) {
                HStack(spacing: 6) {
                    Image(systemName: habit.statusSymbol)
                    if let progress = habit.progress {
                        Text(verbatim: progress).monospacedDigit()
                    } else if habit.isQuit {
                        habit.isDone ? Text("Tutuyor") : Text("Kaçamak")
                    } else {
                        habit.isDone ? Text("Tamam") : Text("İşaretle")
                    }
                }
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .foregroundStyle(habit.isDone ? Color.white : Color.green)
                .background(habit.isDone ? Color.green : Color.green.opacity(0.18), in: Capsule())
            }
            .buttonStyle(.plain)
        }
    }

    private func circular(_ habit: HabitSnapshot) -> some View {
        Button(intent: ToggleHabitIntent(habitID: habit.id)) {
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 1) {
                    Image(systemName: habit.isDone ? "checkmark" : habit.icon)
                        .font(.headline)
                    if let progress = habit.progress {
                        Text(verbatim: progress).font(.caption2.monospacedDigit())
                    }
                }
            }
        }
        .buttonStyle(.plain)
    }

    private func rectangular(_ habit: HabitSnapshot) -> some View {
        Button(intent: ToggleHabitIntent(habitID: habit.id)) {
            HStack(spacing: 8) {
                Image(systemName: habit.statusSymbol).font(.title2)
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: habit.name).font(.headline).lineLimit(1)
                    if let progress = habit.progress {
                        Text(verbatim: progress).monospacedDigit()
                    } else if habit.streak > 0 {
                        Text("\(habit.streak) günlük seri")
                    } else {
                        habit.isDone ? Text("Tamam") : Text("Bekliyor")
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .buttonStyle(.plain)
    }
}

// MARK: Haftalık ilerleme

struct WeekEntry: TimelineEntry {
    let date: Date
    let progress: WeekProgress
    let doneToday: Int
    let totalToday: Int

    static var sample: WeekEntry {
        let calendar = Calendar.current
        let start = calendar.dateInterval(of: .weekOfYear, for: Date())?.start ?? Date()
        let days = (0..<7).map { offset in
            WeekProgress.Day(
                date: calendar.date(byAdding: .day, value: offset, to: start) ?? start,
                done: [3, 4, 2, 4, 1, 0, 0][offset], total: 4, isFuture: offset > 4
            )
        }
        return WeekEntry(date: Date(), progress: WeekProgress(days: days), doneToday: 1, totalToday: 4)
    }
}

struct WeekProvider: TimelineProvider {
    func placeholder(in context: Context) -> WeekEntry { .sample }

    func getSnapshot(in context: Context, completion: @escaping (WeekEntry) -> Void) {
        completion(context.isPreview ? .sample : load())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WeekEntry>) -> Void) {
        let calendar = Calendar.current
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: Date())) ?? Date().addingTimeInterval(3600)
        completion(Timeline(entries: [load()], policy: .after(tomorrow)))
    }

    private func load() -> WeekEntry {
        let context = ModelContext(SharedStore.container)
        let habits = HabitActions.activeHabits(in: context)
        let progress = WeekProgress.make(habits: habits.map(WeekProgress.Input.init))
        let today = progress.days.first { Calendar.current.isDateInToday($0.date) }
        return WeekEntry(date: Date(), progress: progress, doneToday: today?.done ?? 0, totalToday: today?.total ?? 0)
    }
}

/// Haftanın halkası ve yedi günlük şerit. StandBy'da da okunaklı.
struct WeekWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "WeekWidget", provider: WeekProvider()) { entry in
            WeekWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Bu hafta")
        .description("Haftalık ilerleme halkası ve günlere göre durum.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct WeekWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WeekEntry

    var body: some View {
        if family == .systemMedium {
            HStack(spacing: 16) {
                ring.frame(width: 96)
                VStack(alignment: .leading, spacing: 8) {
                    Text("Bu hafta").font(.headline)
                    Text("Bugün \(entry.doneToday)/\(entry.totalToday)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    strip
                }
            }
        } else {
            VStack(spacing: 8) {
                ring
                strip
            }
        }
    }

    private var ring: some View {
        ZStack {
            Circle().stroke(Color.green.opacity(0.2), lineWidth: 10)
            Circle()
                .trim(from: 0, to: entry.progress.fraction)
                .stroke(Color.green, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text(entry.progress.fraction, format: .percent.precision(.fractionLength(0)))
                .font(.system(.title3, design: .rounded).weight(.semibold))
                .minimumScaleFactor(0.6)
        }
        .padding(5)
        .aspectRatio(1, contentMode: .fit)
        .accessibilityElement()
        .accessibilityLabel(Text("Bu hafta"))
        .accessibilityValue(Text(entry.progress.fraction, format: .percent.precision(.fractionLength(0))))
    }

    private var strip: some View {
        HStack(spacing: 4) {
            ForEach(Array(entry.progress.days.enumerated()), id: \.offset) { _, day in
                RoundedRectangle(cornerRadius: 3)
                    .fill(day.isFuture ? Color.secondary.opacity(0.12) : Color.green.opacity(0.2 + 0.8 * day.fraction))
                    .frame(height: 10)
            }
        }
        .accessibilityHidden(true)
    }
}

#Preview(as: .systemSmall) {
    WeekWidget()
} timeline: {
    WeekEntry.sample
}
