import SwiftUI
import SwiftData
import WidgetKit

struct TodayView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Query(filter: #Predicate<Habit> { !$0.isArchived }, sort: \Habit.sortOrder)
    private var habits: [Habit]
    @Query(filter: #Predicate<Habit> { $0.isArchived })
    private var archivedHabits: [Habit]
    @State private var showingOrganize = false
    /// Bir Odak modu filtre uyguluyorsa yalnızca seçilen alışkanlıklar.
    private var visibleHabits: [Habit] {
        FocusFilterStore.visible(habits, ids: FocusFilterStore.habitIDs) { $0.id }
    }

    @State private var showingAdd = false
    @State private var editing: Habit?
    @State private var focusing: Habit?
    @State private var showingNotificationSettings = false
    @State private var showingQuickLog = false
    @State private var showingModules = false
    @State private var showingShared = false
    /// Uygulama kapanınca yarım kalan odak oturumu (varsa); kullanıcıya sorulur.
    @State private var interruptedFocus: FocusSnapshot?
    /// "Devam et" denince odak ekranına aktarılan kayıt.
    @State private var resumingFocus: FocusSnapshot?
    @State private var showingHealthSettings = false
    @State private var routine: RoutineRun?
    /// Süren antrenman (varsa) ve ekranının açık olup olmadığı.
    @State private var activeWorkout = WorkoutRecorder.active
    @State private var showingWorkout = false
    @State private var workoutDenied = false
    /// Widget'tan yapılan işaretlerin uygulama öne gelince görünmesi için listeyi yeniler.
    @State private var refreshToken = UUID()
    /// Silme her zaman onay ister; tam kaydırma yalnızca arşivler (geri alınabilir).
    @State private var deleting: Habit?

    var body: some View {
        NavigationStack {
            Group {
                if habits.isEmpty {
                    ContentUnavailableView {
                        Label("Henüz alışkanlık yok", systemImage: "leaf")
                    } description: {
                        Text("İlk alışkanlığını eklemek için + düğmesine dokun.")
                    } actions: {
                        if !archivedHabits.isEmpty {
                            Button("Arşivi aç (\(archivedHabits.count))") { showingOrganize = true }
                                .accessibilityIdentifier("openArchive")
                        }
                    }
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
                        if let workout = activeWorkout {
                            Button {
                                showingWorkout = true
                            } label: {
                                HStack {
                                    Image(systemName: (WorkoutKind(rawValue: workout.activityType) ?? .walking).symbol)
                                        .foregroundStyle(.green)
                                    Text("\(workout.habitName) sürüyor")
                                    Spacer()
                                    Text(workout.startedAt, style: .timer).monospacedDigit()
                                }
                            }
                            .accessibilityIdentifier("activeWorkoutBanner")
                        }
                        ForEach(groups, id: \.id) { group in
                            Section {
                                ForEach(group.habits) { habit in
                                    row(for: habit)
                                }
                            } header: {
                                if let part = group.part {
                                    HStack {
                                        Label(part.title, systemImage: part.symbol)
                                        Spacer()
                                        let pending = RoutineRun.pending(group.habits)
                                        if pending.count > 1 {
                                            Button("Rutini başlat") {
                                                routine = RoutineRun(title: part.title, habits: pending)
                                            }
                                            .font(.caption.weight(.semibold))
                                            .accessibilityIdentifier("startRoutine-\(part.rawValue)")
                                        }
                                    }
                                } else if groups.count > 1 {
                                    Text("Gün içinde")
                                }
                            }
                        }
                        Section {
                            Button {
                                showingOrganize = true
                            } label: {
                                Label {
                                    archivedHabits.isEmpty ? Text("Sırala ve arşivle") : Text("Sırala ve arşiv (\(archivedHabits.count))")
                                } icon: {
                                    Image(systemName: "arrow.up.arrow.down")
                                }
                                .font(.subheadline)
                            }
                            .accessibilityIdentifier("organize")
                        }
                    }
                    .readableWidth()
                    .id(refreshToken)
                }
            }
            .navigationTitle("Bugün")
            .confirmationDialog(
                "Alışkanlık silinsin mi?",
                isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                titleVisibility: .visible,
                presenting: deleting
            ) { habit in
                Button("Sil", role: .destructive) { delete(habit) }
                Button("Arşivle", systemImage: "archivebox") { archive(habit) }
                Button("Vazgeç", role: .cancel) {}
            } message: { habit in
                Text("\(habit.name) ve bütün kayıtları kalıcı olarak silinir. Arşivlersen geçmişi saklanır.")
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    refreshToken = UUID()
                    checkInterruptedFocus()
                    activeWorkout = WorkoutRecorder.active
                    Task { await HealthSync.syncToday(in: context) }
                }
            }
            // Uygulama açıkken gece yarısı geçerse ekran dünü göstermeye devam etmesin.
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in
                refreshToken = UUID()
                WidgetCenter.shared.reloadAllTimelines()
            }
            .task {
                checkInterruptedFocus()
                await HealthSync.syncToday(in: context)
            }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Alışkanlık ekle", systemImage: "plus") { showingAdd = true }
                }
                if ModuleState.shared.isOn(.shared) {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Ortak alışkanlıklar", systemImage: "person.2") { showingShared = true }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Modüller", systemImage: "square.grid.2x2") { showingModules = true }
                        .accessibilityIdentifier("openModules")
                }
                ToolbarItem(placement: .topBarLeading) {
                    Button("Bildirim ayarları", systemImage: "bell") { showingNotificationSettings = true }
                }
                ToolbarItem(placement: .topBarLeading) {
                    Button("Su ve kafein", systemImage: "drop") { showingQuickLog = true }
                        .accessibilityIdentifier("openQuickLog")
                }
                if HealthWriter.showsSettings {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Sağlık ayarları", systemImage: "heart.text.square") { showingHealthSettings = true }
                    }
                }
            }
            .sheet(isPresented: $showingOrganize) {
                OrganizeView()
            }
            .sheet(isPresented: $showingShared) {
                SharedHabitsView()
            }
            .onReceive(NotificationCenter.default.publisher(for: .sharedHabitsInviteAccepted)) { _ in
                // Davet kabul edildiyse ortak alışkanlıklar modülü kendiliğinden açılır.
                AppModules.set(.shared, true)
                showingShared = true
            }
            .sheet(isPresented: $showingQuickLog, onDismiss: { refreshToken = UUID() }) {
                QuickLogView()
            }
            .sheet(isPresented: $showingModules) {
                ModulesView()
            }
            .sheet(isPresented: $showingNotificationSettings) {
                NotificationSettingsView()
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
            .fullScreenCover(item: $focusing, onDismiss: { resumingFocus = nil }) { habit in
                FocusView(habit: habit, restoring: resumingFocus?.habitID == habit.id ? resumingFocus : nil)
            }
            .alert(
                "Yarım kalan odak oturumu",
                isPresented: Binding(get: { interruptedFocus != nil }, set: { if !$0 { interruptedFocus = nil } }),
                presenting: interruptedFocus
            ) { snapshot in
                // "Devam et" iptal rolünde: sistem ayrıca dördüncü bir "Vazgeç" düğmesi eklemez.
                Button("Devam et", role: .cancel) { resumeFocus(snapshot) }
                Button("Kaydet ve bitir") { saveInterruptedFocus(snapshot) }
                Button("Sil", role: .destructive) { discardInterruptedFocus() }
            } message: { snapshot in
                Text("\(snapshot.habitName) için başlattığın oturum yarıda kaldı. O ana kadar \(snapshot.workedMinutes) dakika çalışmıştın.")
            }
            .fullScreenCover(isPresented: $showingWorkout) {
                if let workout = activeWorkout {
                    WorkoutSessionView(session: workout) { activeWorkout = WorkoutRecorder.active }
                }
            }
            // Aynı görünüme iki uyarı bağlanınca ilki (yarım kalan odak oturumu) hiç açılmıyordu;
            // bu uyarı ayrı bir arka plan görünümüne bağlanır.
            .background {
                Color.clear
                    .alert("Sağlık izni kapalı", isPresented: $workoutDenied) {
                        Button("Tamam") {}
                    } message: {
                        Text("Antrenmanı kaydetmek için Sağlık'a yazma izni gerekiyor. Sağlık uygulamasında Paylaşım bölümünden Tohum için izinleri açabilirsin.")
                    }
            }
            .fullScreenCover(item: $routine) { run in
                RoutineFlowView(run: run)
            }
        }
    }

    /// Uygulama oturum sırasında kapandıysa yarım kalan oturum sorulur. Kayıt yoksa
    /// kilit ekranında sahipsiz kalmış sayaç temizlenir.
    private func checkInterruptedFocus() {
        guard focusing == nil, interruptedFocus == nil else { return }
        guard FocusRecovery.isEnabled,
              let saved = FocusRecovery.load(),
              let habit = habits.first(where: { $0.id == saved.habitID }) else {
            discardInterruptedFocus()
            return
        }
        let snapshot = saved.caughtUp(live: LiveActivityManager.shared.currentState, now: Date())
        // Kilit ekranından "Bitir" denmiş: sormadan kaydedilir.
        if FocusBridge.pendingSessionEnd {
            saveInterruptedFocus(snapshot, habit: habit)
        } else {
            // Uygulama açılırken ekran henüz pencereye yerleşmeden istenen uyarı hiç gösterilmiyor
            // (durum dolu kalıyor ama uyarı çıkmıyordu); bu yüzden kısa bir gecikmeyle sorulur.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                guard focusing == nil, interruptedFocus == nil, FocusRecovery.load() != nil else { return }
                interruptedFocus = snapshot
            }
        }
    }

    private func resumeFocus(_ snapshot: FocusSnapshot) {
        guard let habit = habits.first(where: { $0.id == snapshot.habitID }) else {
            discardInterruptedFocus()
            return
        }
        interruptedFocus = nil
        resumingFocus = snapshot
        focusing = habit
    }

    private func saveInterruptedFocus(_ snapshot: FocusSnapshot, habit: Habit? = nil) {
        if let habit = habit ?? habits.first(where: { $0.id == snapshot.habitID }) {
            let session = FocusRecovery.saveInterrupted(
                snapshot, habit: habit,
                pendingBreakSeconds: FocusBridge.pendingBreakSeconds,
                in: context
            )
            let endedAt = snapshot.savedAt
            let minutes = session.actualMinutes
            Task { await HealthWriter.recordFocus(endedAt: endedAt, actualMinutes: minutes) }
        }
        discardInterruptedFocus()
    }

    private func discardInterruptedFocus() {
        interruptedFocus = nil
        FocusRecovery.clear()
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

    /// Günün bölümüne göre gruplar. Hiçbir alışkanlığa bölüm verilmediyse tek, başlıksız grup olur.
    private var groups: [HabitGroup] {
        HabitGroup.make(visibleHabits)
    }

    /// Antrenman ya da egzersiz süresine bağlı alışkanlıklarda Tohum'dan antrenman başlatılabilir.
    private func offersWorkout(_ habit: Habit) -> Bool {
        guard WorkoutRecorder.isOffered, activeWorkout == nil,
              let metric = HealthMetric(typeIdentifier: habit.healthKitTypeIdentifier) else { return false }
        return [.workoutCount, .workoutMinutes, .exerciseMinutes].contains(metric)
    }

    private func startWorkoutButton(for habit: Habit) -> some View {
        Button("Antrenmanı başlat", systemImage: "figure.walk") {
            Task {
                if await WorkoutRecorder.start(for: habit) {
                    activeWorkout = WorkoutRecorder.active
                    showingWorkout = true
                } else {
                    workoutDenied = true
                }
            }
        }
    }

    @ViewBuilder
    private func row(for habit: Habit) -> some View {
        HabitRow(habit: habit)
            .swipeActions(edge: .leading) {
                Button("Düzenle", systemImage: "pencil") { editing = habit }
                    .tint(.blue)
                if ModuleState.shared.isOn(.focus) {
                    Button("Odaklan", systemImage: "timer") { focusing = habit }
                        .tint(.green)
                }
                if offersWorkout(habit) {
                    startWorkoutButton(for: habit).tint(.orange)
                }
                if habit.kind != .quit, !HabitActions.isDone(habit) {
                    skipButton(for: habit).tint(.indigo)
                }
            }
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                Button("Sil", systemImage: "trash", role: .destructive) { deleting = habit }
                Button("Arşivle", systemImage: "archivebox") { archive(habit) }
                    .tint(.gray)
            }
            .contextMenu {
                if ModuleState.shared.isOn(.focus) {
                    Button("Odaklan", systemImage: "timer") { focusing = habit }
                }
                if offersWorkout(habit) {
                    startWorkoutButton(for: habit)
                }
                if habit.kind == .count, habit.countToday() > 0 {
                    Button("Bir azalt", systemImage: "minus.circle") {
                        HabitActions.increment(habit, by: -1, in: context)
                        refreshToken = UUID()
                        WidgetCenter.shared.reloadAllTimelines()
                    }
                }
                if habit.kind != .quit, !HabitActions.isDone(habit) {
                    skipButton(for: habit)
                }
                Button("Düzenle", systemImage: "pencil") { editing = habit }
                Button("Arşivle", systemImage: "archivebox") { archive(habit) }
                Button("Sil", systemImage: "trash", role: .destructive) { deleting = habit }
            }
    }

    private func archive(_ habit: Habit) {
        ReminderScheduler.cancel(habitID: habit.id)
        HabitActions.setArchived(habit, true, in: context)
        ReminderScheduler.resync(in: context)
        WidgetCenter.shared.reloadAllTimelines()
    }

    private func delete(_ habit: Habit) {
        ReminderScheduler.cancel(habitID: habit.id)
        context.delete(habit)
        try? context.save()
        ReminderScheduler.resync(in: context)
        WidgetCenter.shared.reloadAllTimelines()
    }
}

#Preview {
    TodayView()
        .modelContainer(try! SharedStore.inMemoryContainer())
}
