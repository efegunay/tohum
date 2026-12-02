import WidgetKit
import SwiftUI
import SwiftData
import AppIntents

/// Bugünkü su ve hedef, litre olarak.
struct WaterEntry: TimelineEntry {
    let date: Date
    let liters: Double
    let goal: Double

    var fraction: Double { goal > 0 ? min(liters / goal, 1) : 0 }
    var isDone: Bool { goal > 0 && liters >= goal }

    static let sample = WaterEntry(date: Date(), liters: 1.4, goal: 3)
}

enum WaterFormat {
    /// "1,4" gibi: en çok iki ondalık.
    static func liters(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...2)))
    }
}

struct WaterProvider: TimelineProvider {
    /// Sağlık'a bağlı su alışkanlığı yoksa kullanılan hedef (litre).
    static let defaultGoal: Double = 2

    func placeholder(in context: Context) -> WaterEntry { .sample }

    func getSnapshot(in context: Context, completion: @escaping (WaterEntry) -> Void) {
        completion(context.isPreview ? .sample : load())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WaterEntry>) -> Void) {
        let calendar = Calendar.current
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: Date())) ?? Date().addingTimeInterval(3600)
        completion(Timeline(entries: [load()], policy: .after(tomorrow)))
    }

    private func load() -> WaterEntry {
        WaterEntry(date: Date(), liters: IntakeStore.today().waterLiters, goal: Self.goal())
    }

    /// Hedef, Sağlık'taki suya bağlı alışkanlıktan gelir (ör. 3 L).
    static func goal() -> Double {
        let context = ModelContext(SharedStore.container)
        let water = HKWaterIdentifier.value
        let habit = HabitActions.activeHabits(in: context).first { $0.healthKitTypeIdentifier == water }
        guard let target = habit?.targetValue, target > 0 else { return defaultGoal }
        return target
    }
}

/// Sağlık'taki su türünün kimliği (HealthKit'i widget'a eklememek için düz metin).
enum HKWaterIdentifier {
    static let value = "HKQuantityTypeIdentifierDietaryWater"
}

struct WaterWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "WaterWidget", provider: WaterProvider()) { entry in
            WaterWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Su")
        .description("Bugün ne kadar su içtiğini gör, dokunarak ekle.")
        .supportedFamilies([.systemSmall, .accessoryCircular, .accessoryRectangular])
    }
}

struct WaterWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WaterEntry

    private var amountText: String { WaterFormat.liters(entry.liters) }
    private var goalText: String { WaterFormat.liters(entry.goal) }

    var body: some View {
        switch family {
        case .accessoryCircular:
            Gauge(value: entry.fraction) {
                Image(systemName: "drop.fill")
            } currentValueLabel: {
                Text(verbatim: amountText)
            }
            .gaugeStyle(.accessoryCircular)
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Label {
                    Text("Su")
                } icon: {
                    Image(systemName: "drop.fill")
                }
                .font(.headline)
                Text(verbatim: "\(amountText) / \(goalText) L")
                    .monospacedDigit()
                Gauge(value: entry.fraction) { EmptyView() }
                    .gaugeStyle(.accessoryLinearCapacity)
            }
        default:
            small
        }
    }

    private var small: some View {
        VStack(spacing: 6) {
            ZStack {
                Circle()
                    .stroke(Color.blue.opacity(0.2), lineWidth: 8)
                Circle()
                    .trim(from: 0, to: entry.fraction)
                    .stroke(Color.blue, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                VStack(spacing: 0) {
                    Image(systemName: entry.isDone ? "checkmark" : "drop.fill")
                        .font(.caption)
                        .foregroundStyle(.blue)
                    Text(verbatim: amountText)
                        .font(.title3.bold().monospacedDigit())
                    Text(verbatim: "/ \(goalText) L")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 10)
            HStack(spacing: 6) {
                addButton(200)
                addButton(500)
            }
        }
    }

    private func addButton(_ milliliters: Int) -> some View {
        Button(intent: AddWaterIntent(milliliters: milliliters)) {
            Text(verbatim: "+\(milliliters)")
                .font(.caption.bold().monospacedDigit())
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .tint(.blue)
        .accessibilityLabel(Text("\(milliliters) ml su ekle"))
    }
}

#Preview(as: .systemSmall) {
    WaterWidget()
} timeline: {
    WaterEntry.sample
    WaterEntry(date: Date(), liters: 3.2, goal: 3)
}
