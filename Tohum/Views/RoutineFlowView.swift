import SwiftUI
import SwiftData
import WidgetKit

/// Bir rutini adım adım yürütür: her ekranda tek alışkanlık, "Tamamladım" ya da "Geç".
struct RoutineFlowView: View {
    let run: RoutineRun
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var index = 0
    @State private var completed = 0

    private var current: Habit? {
        run.habits.indices.contains(index) ? run.habits[index] : nil
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                if let habit = current {
                    ProgressView(value: Double(index), total: Double(run.habits.count))
                        .tint(.green)
                    Spacer()
                    Image(systemName: habit.icon)
                        .font(.system(size: 72))
                        .foregroundStyle(.green)
                    Text(habit.name)
                        .font(.largeTitle.weight(.semibold))
                        .multilineTextAlignment(.center)
                        .accessibilityIdentifier("routineHabitName")
                    Text("\(index + 1)/\(run.habits.count)")
                        .font(.headline)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button {
                        if !HabitActions.isDone(habit) {
                            HabitActions.toggleToday(habit, in: context)
                        }
                        completed += 1
                        advance()
                    } label: {
                        Text("Tamamladım").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .tint(.green)
                    .accessibilityIdentifier("routineDone")
                    Button("Geç") { advance() }
                        .accessibilityIdentifier("routineSkip")
                } else {
                    Spacer()
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 72))
                        .foregroundStyle(.green)
                    Text("Rutin tamam")
                        .font(.largeTitle.weight(.semibold))
                    Text("\(completed)/\(run.habits.count) alışkanlık tamamlandı")
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("routineSummary")
                    Spacer()
                    Button {
                        dismiss()
                    } label: {
                        Text("Kapat").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .tint(.green)
                }
            }
            .padding(24)
            .navigationTitle(Text(verbatim: run.title))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Kapat") { dismiss() }
                }
            }
        }
    }

    private func advance() {
        WidgetCenter.shared.reloadAllTimelines()
        withAnimation { index += 1 }
    }
}
