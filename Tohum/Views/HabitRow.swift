import SwiftUI
import SwiftData
import WidgetKit

struct HabitRow: View {
    @Environment(\.modelContext) private var context
    let habit: Habit

    private var isDone: Bool { HabitActions.isDone(habit) }
    private var isSkipped: Bool { HabitActions.isSkipped(habit) }

    @State private var confirmingSlip = false

    /// Seri ve nokta şeridinin altındaki kısa durum yazısı.
    private var scheduleNote: Text? {
        if habit.kind == .quit {
            if !isDone { return Text("Bugün kaçamak oldu. Yarın yeniden başlar.") }
            return Text("\(habit.currentStreak) gündür tutuyor")
        }
        if habit.kind == .count, !isSkipped {
            let progress = "\(HabitCountFormat.text(habit.countToday())) / \(HabitCountFormat.text(habit.targetValue))"
            return Text(verbatim: habit.unit.isEmpty ? progress : "\(progress) \(habit.unit)")
        }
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
                .foregroundStyle(habit.color)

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
                        Image(systemName: metric == .water ? "drop.fill" : "heart.fill")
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
                if let goal = habit.goal {
                    GoalBar(goal: goal, color: habit.color)
                }
            }

            Spacer()

            Button(action: toggle) {
                Image(systemName: buttonSymbol)
                    .font(.title2)
                    .foregroundStyle(buttonColor)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(buttonLabel)
            .accessibilityIdentifier("habitButton")
        }
        .confirmationDialog("Bugün kaçamak oldu mu?", isPresented: $confirmingSlip, titleVisibility: .visible) {
            Button("Evet, sayacı sıfırla", role: .destructive) {
                HabitActions.toggleToday(habit, in: context)
                WidgetCenter.shared.reloadAllTimelines()
            }
            Button("Vazgeç", role: .cancel) {}
        } message: {
            Text("Olur böyle şeyler. Sayaç yarın yeniden başlar, önceki kayıtların silinmez.")
        }
        .padding(.vertical, 4)
        // Ayırıcı çizgi satırın solundan başlasın (varsayılan, ilk yazının hizasını alıyordu).
        .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
    }

    private var buttonSymbol: String {
        switch habit.kind {
        case .quit: return isDone ? "checkmark.shield.fill" : "xmark.shield"
        case .count where !isDone && !isSkipped: return "plus.circle"
        default: return isDone ? "checkmark.circle.fill" : (isSkipped ? "moon.zzz.fill" : "circle")
        }
    }

    private var buttonColor: Color {
        if habit.kind == .quit { return isDone ? .green : .red }
        if habit.kind == .count, !isDone, !isSkipped { return .green }
        return isDone ? .green : .secondary
    }

    private var buttonLabel: Text {
        switch habit.kind {
        case .quit: return isDone ? Text("Kaçamak kaydet") : Text("Kaçamağı geri al")
        case .count where !isDone: return Text("Bir artır")
        default: return isDone ? Text("İşareti kaldır") : Text("Tamamlandı olarak işaretle")
        }
    }

    private func toggle() {
        if habit.kind == .quit, isDone {
            // Yanlışlıkla dokunuşla sayaç sıfırlanmasın.
            confirmingSlip = true
            return
        }
        if habit.kind == .count, !isDone {
            HabitActions.increment(habit, in: context)
            WidgetCenter.shared.reloadAllTimelines()
            return
        }
        HabitActions.toggleToday(habit, in: context)
        WidgetCenter.shared.reloadAllTimelines()
    }
}

/// Süreli hedefin ilerleme çubuğu ve kısa durumu.
struct GoalBar: View {
    let goal: GoalProgress
    var color: Color = .green

    private var note: Text {
        switch goal.state {
        case .reached: Text("Hedef tamamlandı: \(goal.done)/\(goal.target)")
        case .expired: Text("Hedef süresi doldu: \(goal.done)/\(goal.target)")
        case .active: Text("Hedef \(goal.done)/\(goal.target), \(goal.daysLeft) gün kaldı")
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            ProgressView(value: goal.fraction)
                .tint(goal.state == .expired ? .secondary : color)
            HStack(spacing: 4) {
                if goal.state == .reached {
                    Image(systemName: "rosette").foregroundStyle(.orange)
                }
                note
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("goalBar")
    }
}
