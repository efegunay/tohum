import SwiftUI
import SwiftData
import WidgetKit

struct HabitRow: View {
    @Environment(\.modelContext) private var context
    let habit: Habit

    private var isDone: Bool { HabitActions.isDone(habit) }
    private var isSkipped: Bool { HabitActions.isSkipped(habit) }

    /// Seri ve nokta şeridinin altındaki kısa durum yazısı.
    private var scheduleNote: Text? {
        if isSkipped { return Text("Bugün atlandı, serin korunuyor") }
        if case .weekly(let times) = habit.schedule {
            return Text("Bu hafta \(habit.completionsThisWeek())/\(times)")
        }
        if !habit.schedule.isScheduled(on: Date()) { return Text("Bugün planlı değil") }
        return nil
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
                            value: HealthProgress.shared.values[habit.id],
                            target: habit.targetValue
                        ))
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("healthProgress")
                }
                HStack(spacing: 4) {
                    ForEach(Array(StreakCalculator.lastSevenDays(completedDays: habit.completedDays).enumerated()), id: \.offset) { _, done in
                        RoundedRectangle(cornerRadius: 2)
                            .fill(done ? Color.green : Color.secondary.opacity(0.2))
                            .frame(width: 10, height: 10)
                    }
                    let streak = habit.currentStreak
                    if streak > 0 {
                        HStack(spacing: 2) {
                            Image(systemName: "flame.fill")
                            // Haftalık hedefte seri hafta olarak sayılır.
                            if habit.schedule.isWeekly {
                                Text("\(streak) hafta")
                            } else {
                                Text(verbatim: "\(streak)")
                            }
                        }
                        .font(.caption)
                        .foregroundStyle(.orange)
                        .padding(.leading, 6)
                    }
                }
                if let scheduleNote {
                    scheduleNote
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("scheduleNote")
                }
            }

            Spacer()

            Button(action: toggle) {
                Image(systemName: isDone ? "checkmark.circle.fill" : (isSkipped ? "moon.zzz.fill" : "circle"))
                    .font(.title2)
                    .foregroundStyle(isDone ? Color.green : Color.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isDone ? Text("İşareti kaldır") : Text("Tamamlandı olarak işaretle"))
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
