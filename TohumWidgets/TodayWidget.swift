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
    /// Sayılan alışkanlıkta "3/8" gibi ilerleme; diğerlerinde nil.
    var progress: String?
    /// Bırakma alışkanlığı widget'tan işaretlenmez.
    var isQuit = false
}

extension HabitSnapshot {
    /// `now`: hangi günün durumu (gece yarısı girdisi için yarın).
    init(_ habit: Habit, now: Date = Date()) {
        let isCount = habit.kind == .count
        let isDone = HabitActions.isDone(habit, on: now)
        let streak = habit.kind == .quit && !isDone ? 0 : StreakCalculator.currentStreak(
            completedDays: habit.kind == .quit ? habit.cleanDays(today: now) : habit.completedDays,
            skippedDays: habit.skippedDays, schedule: habit.schedule, today: now
        )
        self.init(
            id: habit.id,
            name: habit.name,
            icon: habit.icon,
            isDone: isDone,
            streak: streak,
            progress: isCount ? "\(HabitCountFormat.text(habit.countToday(now: now)))/\(HabitCountFormat.text(habit.targetValue))" : nil,
            isQuit: habit.kind == .quit
        )
    }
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
        // Sistem yenilemeyi geciktirse bile gece yarısında boş işaretli gün hazır beklesin.
        completion(Timeline(entries: [load(), load(at: tomorrow)], policy: .after(tomorrow)))
    }

    private func load(at date: Date = Date()) -> TodayEntry {
        let context = ModelContext(SharedStore.container)
        let habits = HabitActions.activeHabits(in: context).map { HabitSnapshot($0, now: date) }
        return TodayEntry(date: date, habits: habits)
    }
}

extension HabitSnapshot {
    /// Satırdaki durum simgesi: sayılan alışkanlıkta "+", bırakmada kalkan.
    var statusSymbol: String {
        if isQuit { return isDone ? "shield.lefthalf.filled" : "shield.slash" }
        if isDone { return "checkmark.circle.fill" }
        return progress == nil ? "circle" : "plus.circle"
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
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryCircular, .accessoryRectangular, .accessoryInline])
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
        case .systemLarge: list(limit: 10, showStreak: true)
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
                            Image(systemName: habit.statusSymbol)
                                .foregroundStyle(habit.isDone ? Color.green : Color.secondary)
                            Text(verbatim: habit.name)
                                .font(.subheadline)
                                .lineLimit(1)
                                .strikethrough(habit.isDone && !habit.isQuit, color: .secondary)
                            Spacer(minLength: 0)
                            if let progress = habit.progress {
                                Text(verbatim: progress)
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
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
