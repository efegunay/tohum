import SwiftUI
import SwiftData

struct StatsView: View {
    @Query(filter: #Predicate<Habit> { !$0.isArchived }, sort: \Habit.sortOrder)
    private var habits: [Habit]

    var body: some View {
        NavigationStack {
            Group {
                if habits.isEmpty {
                    ContentUnavailableView(
                        "Henüz istatistik yok",
                        systemImage: "chart.bar",
                        description: Text("Alışkanlık ekleyip işaretledikçe burada ilerlemeni göreceksin.")
                    )
                } else {
                    List {
                        Section {
                            SummaryRow(habits: habits)
                        }
                        WeeklyInsightsSections(habits: habits)
                        ForEach(habits) { habit in
                            Section {
                                HabitStatsCard(habit: habit, stats: HabitStats(habit: habit))
                            }
                        }
                    }
                }
            }
            .navigationTitle("İstatistik")
        }
    }
}

private struct SummaryRow: View {
    let habits: [Habit]

    var body: some View {
        // Bugün planlı olmayan alışkanlıklar paydaya girmez (yapıldıysa yine sayılır).
        let today = habits.filter { HabitActions.isDone($0) || ($0.schedule.isScheduled(on: Date()) && !HabitActions.isSkipped($0)) }
        let done = today.filter { HabitActions.isDone($0) }.count
        let best = habits.map { HabitStats(habit: $0).longestStreak }.max() ?? 0
        HStack {
            StatTile(value: Text(verbatim: "\(done)/\(today.count)"), label: Text("Bugün"))
            Divider()
            StatTile(value: Text(verbatim: "\(best)"), label: Text("En uzun seri"))
        }
    }
}

private struct HabitStatsCard: View {
    let habit: Habit
    let stats: HabitStats
    @Environment(\.modelContext) private var context

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label {
                Text(verbatim: habit.name).font(.headline)
            } icon: {
                Image(systemName: habit.icon).foregroundStyle(.green)
            }

            HStack {
                StatTile(value: Text(verbatim: "\(stats.currentStreak)"), label: Text("Seri"))
                Divider()
                StatTile(value: Text(verbatim: "\(stats.longestStreak)"), label: Text("En uzun seri"))
                Divider()
                StatTile(value: Text(stats.completionRate, format: .percent.precision(.fractionLength(0))), label: Text("Son 30 gün"))
            }

            LazyVGrid(columns: columns, spacing: 4) {
                ForEach(Array(stats.recentDays.enumerated()), id: \.offset) { _, done in
                    RoundedRectangle(cornerRadius: 3)
                        .fill(done ? Color.green : Color.secondary.opacity(0.15))
                        .aspectRatio(1, contentMode: .fit)
                }
            }
            .accessibilityElement()
            .accessibilityLabel(Text("Son 5 haftada \(stats.recentDays.filter { $0 }.count) gün tamamlandı"))

            Text("Son 5 hafta. En sağ alttaki kare bugün.")
                .font(.caption)
                .foregroundStyle(.secondary)

            let focusMinutes = FocusSession.totalMinutes(for: habit.id, in: context)
            if focusMinutes > 0 {
                Label {
                    Text("Toplam odak: \(Duration.seconds(focusMinutes * 60).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated)))")
                } icon: {
                    Image(systemName: "timer")
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("focusTotal")
            }
        }
        .padding(.vertical, 4)
    }
}

private struct StatTile: View {
    let value: Text
    let label: Text

    var body: some View {
        VStack(spacing: 2) {
            value.font(.title2.weight(.semibold).monospacedDigit())
            label.font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}

#Preview {
    StatsView()
        .modelContainer(try! SharedStore.inMemoryContainer())
}
