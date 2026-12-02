import SwiftUI
import SwiftData

struct StatsView: View {
    @Query(filter: #Predicate<Habit> { !$0.isArchived }, sort: \Habit.sortOrder)
    private var habits: [Habit]
    @State private var showingYear = false
    @State private var showingData = false
    @AppStorage(HealthInsights.defaultsKey) private var insightsEnabled = false
    @State private var healthHistory: [HealthMetric: [Date: Double]] = [:]
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    /// Özet bütün alışkanlıkların bütün geçmişini tarar: ekranı dondurmasın diye arka planda hesaplanır.
    @State private var summary: StatsSummary?

    /// İşaretler değişince (kayıt ya da sekmeye dönüş) özet yeniden hesaplanır.
    @State private var summaryToken = UUID()

    private var summaryKey: [AnyHashable] {
        [habits.map(\.persistentModelID), scenePhase == .active, summaryToken]
    }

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
                            SummaryRow(summary: summary)
                        }
                        WeeklyInsightsSections(habits: habits, history: healthHistory)
                        // Kartlar göründükçe hesaplanır; yüzlerce alışkanlıkta hepsi birden hesaplanmaz.
                        ForEach(habits) { habit in
                            Section {
                                HabitStatsCard(habit: habit, stats: HabitStats(habit: habit))
                            }
                        }
                    }
                    .task(id: summaryKey) {
                        let loaded = await StatsSummary.load(from: context.container)
                        if loaded != summary { summary = loaded }
                    }
                    .onAppear { summaryToken = UUID() }
                    .onReceive(NotificationCenter.default.publisher(for: ModelContext.didSave)) { _ in
                        summaryToken = UUID()
                    }
                    .readableWidth()
                }
            }
            .task(id: insightsEnabled) {
                guard insightsEnabled else { return }
                let loaded = await WeeklyInsightsSections.loadHistory()
                // Aynı veri yeniden gelince listeyi boşuna yeniden çizme.
                if loaded != healthHistory { healthHistory = loaded }
            }
            .navigationTitle("İstatistik")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Veriler", systemImage: "externaldrive") { showingData = true }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("Yıl özeti", systemImage: "sparkles.rectangle.stack") { showingYear = true }
                }
            }
            .sheet(isPresented: $showingYear) {
                YearReviewView()
            }
            .sheet(isPresented: $showingData) {
                DataView()
            }
        }
    }
}

private struct SummaryRow: View {
    let summary: StatsSummary?

    var body: some View {
        HStack {
            StatTile(value: Text(verbatim: summary.map { "\($0.doneToday)/\($0.expectedToday)" } ?? "–"), label: Text("Bugün"))
            Divider()
            StatTile(value: Text(verbatim: summary.map { String($0.bestStreak) } ?? "–"), label: Text("En uzun seri"))
        }
    }
}

private struct HabitStatsCard: View {
    let habit: Habit
    let stats: HabitStats
    @Environment(\.modelContext) private var context

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label {
                Text(verbatim: habit.name).font(.headline)
            } icon: {
                Image(systemName: habit.icon).foregroundStyle(habit.color)
            }
            if habit.badgeCount > 0 {
                Label {
                    Text("\(habit.badgeCount) hedef tamamlandı")
                } icon: {
                    Image(systemName: "rosette").foregroundStyle(.orange)
                }
                .font(.caption)
                .accessibilityIdentifier("badges")
            }

            HStack {
                StatTile(value: Text(verbatim: "\(stats.currentStreak)"), label: Text("Seri"))
                Divider()
                StatTile(value: Text(verbatim: "\(stats.longestStreak)"), label: Text("En uzun seri"))
                Divider()
                StatTile(value: Text(stats.completionRate, format: .percent.precision(.fractionLength(0))), label: Text("Son 30 gün"))
            }
            .fixedSize(horizontal: false, vertical: true)

            // Liste satırında tembel ızgara geç boyutlanıp kaydırma yerini oynatıyordu; düz ızgara.
            Grid(horizontalSpacing: 4, verticalSpacing: 4) {
                ForEach(Array(stride(from: 0, to: stats.recentDays.count, by: 7)), id: \.self) { start in
                    GridRow {
                        ForEach(start..<min(start + 7, stats.recentDays.count), id: \.self) { index in
                            RoundedRectangle(cornerRadius: 3)
                                .fill(stats.recentDays[index] ? Color.green : Color.secondary.opacity(0.15))
                        }
                    }
                }
            }
            // Yüksekliği genişlikten gelsin (7 sütun, 5 satır kare); yoksa satır boyu şişip
            // üstteki sayı kutularını uzatıyordu. iPad'de kareler dev olmasın diye en fazla 380.
            .aspectRatio(7.0 / 5.0, contentMode: .fit)
            .frame(maxWidth: 380, alignment: .leading)
            .accessibilityElement()
            .accessibilityLabel(Text("Son 5 haftada \(stats.recentDays.filter { $0 }.count) gün tamamlandı"))

            Text("Son 5 hafta. En sağ alttaki kare bugün.")
                .font(.caption)
                .foregroundStyle(.secondary)

            if stats.currentStreak > 0 {
                ShareLink(
                    item: ShareCard {
                        ShareCard.image(of: StreakCardView(
                            name: habit.name, icon: habit.icon, streak: stats.currentStreak,
                            longest: stats.longestStreak, isQuit: habit.kind == .quit
                        ))
                    },
                    preview: SharePreview(Text(verbatim: habit.name))
                ) {
                    Label("Seriyi paylaş", systemImage: "square.and.arrow.up")
                        .font(.caption)
                }
                .buttonStyle(.borderless)
                .accessibilityIdentifier("shareStreak")
            }

            let focusMinutes = FocusSession.totalMinutes(for: habit.id, in: context)
            if focusMinutes > 0 {
                Label {
                    Text("Toplam odak: \(FocusSession.durationText(minutes: focusMinutes))")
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

struct StatsSummary: Equatable, Sendable {
    let doneToday: Int
    /// Bugün planlı olmayan alışkanlıklar paydaya girmez (yapıldıysa yine sayılır).
    let expectedToday: Int
    let bestStreak: Int

    static func load(from container: ModelContainer) async -> StatsSummary {
        await Task.detached(priority: .userInitiated) {
            let habits = HabitActions.activeHabits(in: ModelContext(container))
            let now = Date()
            let today = habits.filter { HabitActions.isDone($0, on: now) || ($0.schedule.isScheduled(on: now) && !HabitActions.isSkipped($0, on: now)) }
            return StatsSummary(
                doneToday: today.filter { HabitActions.isDone($0, on: now) }.count,
                expectedToday: today.count,
                bestStreak: habits.map { HabitStats(habit: $0, today: now).longestStreak }.max() ?? 0
            )
        }.value
    }
}
