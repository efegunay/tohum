import SwiftUI
import SwiftData
import WidgetKit

struct HabitRow: View {
    @Environment(\.modelContext) private var context
    let habit: Habit

    private var completedDays: Set<Date> {
        Set((habit.logs ?? []).map(\.day))
    }

    private var todayLog: HabitLog? {
        let today = Calendar.current.startOfDay(for: Date())
        return (habit.logs ?? []).first { $0.day == today }
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: habit.icon)
                .font(.title3)
                .frame(width: 32)
                .foregroundStyle(.green)

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(habit.name)
                        .font(.headline)
                    if habit.reminderHour != nil {
                        Image(systemName: "bell.fill")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .accessibilityLabel(Text("Hatırlatıcı açık"))
                    }
                }
                if let metric = HealthMetric(typeIdentifier: habit.healthKitTypeIdentifier) {
                    // Label liste içinde ikonla yazı arasına fazla boşluk bırakıyor; HStack ile yan yana durur.
                    HStack(spacing: 4) {
                        Image(systemName: "heart.fill")
                        Text(verbatim: metric.progressText(
                            value: HealthProgress.shared.values[habit.id] ?? 0,
                            target: habit.targetValue
                        ))
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("healthProgress")
                }
                HStack(spacing: 4) {
                    ForEach(Array(StreakCalculator.lastSevenDays(completedDays: completedDays).enumerated()), id: \.offset) { _, done in
                        RoundedRectangle(cornerRadius: 2)
                            .fill(done ? Color.green : Color.secondary.opacity(0.2))
                            .frame(width: 10, height: 10)
                    }
                    let streak = StreakCalculator.currentStreak(completedDays: completedDays)
                    if streak > 0 {
                        HStack(spacing: 2) {
                            Image(systemName: "flame.fill")
                            Text(verbatim: "\(streak)")
                        }
                        .font(.caption)
                        .foregroundStyle(.orange)
                        .padding(.leading, 6)
                    }
                }
            }

            Spacer()

            Button(action: toggle) {
                Image(systemName: todayLog == nil ? "circle" : "checkmark.circle.fill")
                    .font(.title2)
                    .foregroundStyle(todayLog == nil ? Color.secondary : Color.green)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(todayLog == nil ? Text("Tamamlandı olarak işaretle") : Text("İşareti kaldır"))
        }
        .padding(.vertical, 4)
        // Ayırıcı çizgi satırın solundan başlasın (varsayılan, ilk yazının hizasını alıyordu).
        .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
    }

    private func toggle() {
        HabitActions.toggleToday(habit, in: context)
        WidgetCenter.shared.reloadAllTimelines()
    }
}
