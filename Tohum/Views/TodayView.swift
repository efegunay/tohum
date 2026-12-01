import SwiftUI
import SwiftData
import WidgetKit

struct TodayView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Query(filter: #Predicate<Habit> { !$0.isArchived }, sort: \Habit.sortOrder)
    private var habits: [Habit]
    /// Bir Odak modu filtre uyguluyorsa yalnızca seçilen alışkanlıklar.
    private var visibleHabits: [Habit] {
        FocusFilterStore.visible(habits, ids: FocusFilterStore.habitIDs) { $0.id }
    }

    @State private var showingAdd = false
    @State private var editing: Habit?
    @State private var focusing: Habit?
    @State private var showingHealthSettings = false
    /// Widget'tan yapılan işaretlerin uygulama öne gelince görünmesi için listeyi yeniler.
    @State private var refreshToken = UUID()

    var body: some View {
        NavigationStack {
            Group {
                if habits.isEmpty {
                    ContentUnavailableView(
                        "Henüz alışkanlık yok",
                        systemImage: "leaf",
                        description: Text("İlk alışkanlığını eklemek için + düğmesine dokun.")
                    )
                } else {
                    List {
                        if visibleHabits.count < habits.count {
                            Label {
                                Text("Odak filtresi açık: \(visibleHabits.count)/\(habits.count) alışkanlık gösteriliyor")
                            } icon: {
                                Image(systemName: "moon.fill")
                            }
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier("focusFilterBanner")
                        }
                        ForEach(visibleHabits) { habit in
                            HabitRow(habit: habit)
                                .swipeActions(edge: .leading) {
                                    Button("Düzenle", systemImage: "pencil") { editing = habit }
                                        .tint(.blue)
                                    Button("Odaklan", systemImage: "timer") { focusing = habit }
                                        .tint(.green)
                                    if !HabitActions.isDone(habit) {
                                        skipButton(for: habit).tint(.indigo)
                                    }
                                }
                                .contextMenu {
                                    Button("Odaklan", systemImage: "timer") { focusing = habit }
                                    if !HabitActions.isDone(habit) {
                                        skipButton(for: habit)
                                    }
                                    Button("Düzenle", systemImage: "pencil") { editing = habit }
                                }
                        }
                        .onDelete(perform: delete)
                    }
                    .id(refreshToken)
                }
            }
            .navigationTitle("Bugün")
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    refreshToken = UUID()
                    endOrphanedFocusActivity()
                    Task { await HealthSync.syncToday(in: context) }
                }
            }
            .task { await HealthSync.syncToday(in: context) }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Alışkanlık ekle", systemImage: "plus") { showingAdd = true }
                }
                if HealthWriter.showsSettings {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Sağlık ayarları", systemImage: "heart.text.square") { showingHealthSettings = true }
                    }
                }
            }
            .sheet(isPresented: $showingHealthSettings) {
                HealthSettingsView()
            }
            .sheet(isPresented: $showingAdd) {
                HabitFormView()
            }
            .sheet(item: $editing) { habit in
                HabitFormView(habit: habit)
            }
            .fullScreenCover(item: $focusing) { habit in
                FocusView(habit: habit)
            }
        }
    }

    /// Uygulama oturum sırasında kapandıysa kilit ekranında sahipsiz bir sayaç kalabilir.
    /// Açık bir odak ekranı yokken öne gelindiğinde temizlenir.
    private func endOrphanedFocusActivity() {
        guard focusing == nil else { return }
        LiveActivityManager.shared.endAll()
        FocusBridge.clear()
    }

    /// Hastalık ya da tatil günü: bugün atlanır, seri bozulmaz.
    @ViewBuilder
    private func skipButton(for habit: Habit) -> some View {
        let skipped = HabitActions.isSkipped(habit)
        Button {
            HabitActions.toggleSkipToday(habit, in: context)
            refreshToken = UUID()
            WidgetCenter.shared.reloadAllTimelines()
        } label: {
            if skipped {
                Label("Atlamayı geri al", systemImage: "arrow.uturn.backward")
            } else {
                Label("Bugünü atla", systemImage: "moon.zzz")
            }
        }
    }

    private func delete(at offsets: IndexSet) {
        let shown = visibleHabits
        for index in offsets {
            ReminderScheduler.cancel(habitID: shown[index].id)
            context.delete(shown[index])
        }
        try? context.save()
        WidgetCenter.shared.reloadAllTimelines()
    }
}

#Preview {
    TodayView()
        .modelContainer(try! SharedStore.inMemoryContainer())
}
