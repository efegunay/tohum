import WidgetKit
import SwiftUI
import SwiftData
import AppIntents

/// Widget'ın gösterdiği, veritabanından bağımsız küçük kopya.
struct HabitSnapshot: Identifiable {
    let id: UUID
    let name: String
    let icon: String
    let isDone: Bool
    let streak: Int
}

struct TodayEntry: TimelineEntry {
    let date: Date
    let habits: [HabitSnapshot]

    var doneCount: Int { habits.filter(\.isDone).count }
    var nextUndone: HabitSnapshot? { habits.first { !$0.isDone } }

    static let sample = TodayEntry(date: Date(), habits: [
        HabitSnapshot(id: UUID(), name: "Kitap oku", icon: "book", isDone: true, streak: 4),
        HabitSnapshot(id: UUID(), name: "Yürüyüş", icon: "figure.run", isDone: false, streak: 2),
        HabitSnapshot(id: UUID(), name: "Su iç", icon: "drop", isDone: false, streak: 0),
    ])
}

struct TodayProvider: TimelineProvider {
    func placeholder(in context: Context) -> TodayEntry { .sample }

    func getSnapshot(in context: Context, completion: @escaping (TodayEntry) -> Void) {
        completion(context.isPreview ? .sample : load())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TodayEntry>) -> Void) {
        // Gece yarısı yeni gün başlar: işaretler sıfırlanmış haliyle yeniden çizilir.
        let calendar = Calendar.current
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: Date())) ?? Date().addingTimeInterval(3600)
        completion(Timeline(entries: [load()], policy: .after(tomorrow)))
    }

    private func load() -> TodayEntry {
        let context = ModelContext(SharedStore.container)
        let habits = HabitActions.activeHabits(in: context).map { habit in
            let days = Set((habit.logs ?? []).map(\.day))
            return HabitSnapshot(
                id: habit.id,
                name: habit.name,
                icon: habit.icon,
                isDone: HabitActions.isDone(habit),
                streak: StreakCalculator.currentStreak(completedDays: days)
            )
        }
        return TodayEntry(date: Date(), habits: habits)
    }
}

struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "TodayWidget", provider: TodayProvider()) { entry in
            TodayWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Bugünkü alışkanlıklar")
        .description("Alışkanlıklarını gör ve dokunarak işaretle.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct TodayWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: TodayEntry

    var body: some View {
        switch family {
        case .accessoryCircular: circular
        case .accessoryRectangular: rectangular
        case .accessoryInline: Text("\(entry.doneCount)/\(entry.habits.count) alışkanlık")
        case .systemMedium: list(limit: 4, showStreak: true)
        default: list(limit: 3, showStreak: false)
        }
    }

    // MARK: Ana ekran

    private func list(limit: Int, showStreak: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Bugün").font(.headline)
                Spacer()
                Text(verbatim: "\(entry.doneCount)/\(entry.habits.count)")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            if entry.habits.isEmpty {
                Spacer()
                Text("Uygulamadan alışkanlık ekle")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
            } else {
                ForEach(entry.habits.prefix(limit)) { habit in
                    Button(intent: ToggleHabitIntent(habitID: habit.id)) {
                        HStack(spacing: 6) {
                            Image(systemName: habit.isDone ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(habit.isDone ? Color.green : Color.secondary)
                            Text(verbatim: habit.name)
                                .font(.subheadline)
                                .lineLimit(1)
                                .strikethrough(habit.isDone, color: .secondary)
                            Spacer(minLength: 0)
                            if showStreak && habit.streak > 0 {
                                Label {
                                    Text(verbatim: "\(habit.streak)")
                                } icon: {
                                    Image(systemName: "flame.fill")
                                }
                                .font(.caption)
                                .foregroundStyle(.orange)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
                Spacer(minLength: 0)
            }
        }
    }

    // MARK: Kilit ekranı

    private var circular: some View {
        Gauge(value: Double(entry.doneCount), in: 0...Double(max(entry.habits.count, 1))) {
            Image(systemName: "leaf")
        } currentValueLabel: {
            Text(verbatim: "\(entry.doneCount)/\(entry.habits.count)")
        }
        .gaugeStyle(.accessoryCircularCapacity)
    }

    private var rectangular: some View {
        VStack(alignment: .leading, spacing: 2) {
            Label {
                Text(verbatim: "Tohum")
            } icon: {
                Image(systemName: "leaf")
            }
            .font(.headline)
            Text("\(entry.doneCount)/\(entry.habits.count) tamamlandı")
            if let next = entry.nextUndone {
                Text(verbatim: next.name).foregroundStyle(.secondary).lineLimit(1)
            } else if !entry.habits.isEmpty {
                Text("Hepsi tamam").foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

#Preview(as: .systemSmall) {
    TodayWidget()
} timeline: {
    TodayEntry.sample
}
