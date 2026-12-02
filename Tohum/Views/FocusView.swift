import SwiftUI
import UserNotifications
import SwiftData
import WidgetKit

/// Odak oturumunun süresi.
enum FocusMode: Hashable {
    case timer(minutes: Int)
    case stopwatch
}

/// Bir alışkanlık için odak akışı: önce süre seçilir, sonra sayaç ekranı açılır.
struct FocusView: View {
    let habit: Habit
    /// Uygulama oturum sırasında kapandıysa kaldığı yerden sürdürülecek kayıt.
    var restoring: FocusSnapshot?
    @Environment(\.dismiss) private var dismiss
    @State private var mode: FocusMode?

    var body: some View {
        if let restoring {
            FocusSessionView(habit: habit, restoring: restoring) { dismiss() }
        } else if let mode {
            FocusSessionView(habit: habit, mode: mode) { dismiss() }
        } else {
            FocusSetupView(habit: habit, onStart: { mode = $0 }, onCancel: { dismiss() })
        }
    }
}

private struct FocusSetupView: View {
    let habit: Habit
    let onStart: (FocusMode) -> Void
    let onCancel: () -> Void

    private let presets = [15, 25, 45, 60]
    @AppStorage(FocusCoach.defaultsKey) private var breakSuggestions = true

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(presets, id: \.self) { minutes in
                        Button {
                            onStart(.timer(minutes: minutes))
                        } label: {
                            Label {
                                Text("\(minutes) dakika")
                            } icon: {
                                Image(systemName: "timer")
                            }
                        }
                        .accessibilityIdentifier("focusPreset\(minutes)")
                    }
                } header: {
                    Text("Ne kadar odaklanacaksın?")
                }
                Section {
                    Button {
                        onStart(.stopwatch)
                    } label: {
                        Label("Süre tutmadan başla", systemImage: "stopwatch")
                    }
                } footer: {
                    Text("Süre dolsa da oturum kendiliğinden bitmez. İstediğin zaman mola verebilirsin.")
                }
                Section {
                    Toggle("Mola öner", isOn: $breakSuggestions)
                        .accessibilityIdentifier("focusBreakSuggestions")
                } footer: {
                    Text("25 dakika aralıksız çalışınca kısa bir mola hatırlatılır.")
                }
            }
            .foregroundStyle(.primary)
            .navigationTitle(Text(verbatim: habit.name))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Vazgeç", action: onCancel)
                }
            }
        }
    }
}

/// Sayaç ekranı. Sayaç duvar saatine göre ilerler; uygulama arkadayken kilit ekranındaki
/// görünüm saymaya devam eder ve uygulama öne gelince ikisi eşitlenir.
struct FocusSessionView: View {
    let habit: Habit
    let onClose: () -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase

    @State private var timerState: FocusTimerState
    @State private var isRunning = false
    @State private var runAnchor: Date?
    @State private var ticker: Timer?
    @State private var startedAt = Date()
    @State private var hasStarted = false
    @State private var isFinishing = false

    @State private var isOnBreak = false
    @State private var breakStartedAt: Date?
    @State private var breakSeconds = 0
    @State private var finishedBreakSeconds: [Int] = []

    @State private var showingTimeUp = false
    @State private var showingExitConfirm = false

    private let restoring: FocusSnapshot?
    @State private var note = ""
    @State private var showingNote = false
    /// Son mola bittiğinde (ya da öneri ertelendiğinde) çalışılmış olan süre.
    @State private var workedAtLastBreak = 0
    @State private var ticksSinceSave = 0
    @State private var summary: FocusSummary?
    @AppStorage(FocusCoach.defaultsKey) private var breakSuggestions = true

    init(habit: Habit, restoring: FocusSnapshot, onClose: @escaping () -> Void) {
        self.habit = habit
        self.onClose = onClose
        self.restoring = restoring
        _timerState = State(initialValue: restoring.timer)
    }

    init(habit: Habit, mode: FocusMode, onClose: @escaping () -> Void) {
        self.habit = habit
        self.onClose = onClose
        self.restoring = nil
        switch mode {
        case .timer(let minutes):
            var timer = FocusTimerState.countdown(minutes: minutes)
            #if DEBUG
            // Elle deneme için: `-focusTestSeconds 20` ile geri sayım birkaç saniyeye iner.
            let seconds = UserDefaults.standard.integer(forKey: "focusTestSeconds")
            if seconds > 0 { timer.totalSeconds = seconds; timer.secondsRemaining = seconds }
            #endif
            _timerState = State(initialValue: timer)
        case .stopwatch:
            _timerState = State(initialValue: .stopwatch)
        }
    }

    // MARK: Görünüm

    private var accent: Color {
        if isOnBreak { return .teal }
        return timerState.isOverrun ? .orange : .green
    }

    private var timeText: String {
        let text = Self.format(timerState.displaySeconds)
        return timerState.isOverrun ? "+" + text : text
    }

    private var statusText: LocalizedStringKey {
        if timerState.isOverrun { return "Devam ediyorsun" }
        if !isRunning { return "Duraklatıldı" }
        return "Odaklanıyorsun"
    }

    private var showsBreakSuggestion: Bool {
        breakSuggestions && !isOnBreak && isRunning
            && FocusCoach.suggestsBreak(workedSeconds: timerState.workedSeconds, workedAtLastBreak: workedAtLastBreak)
    }

    private var suggestedBreakMinutes: Int {
        FocusCoach.suggestedBreakMinutes(breaksTaken: finishedBreakSeconds.count)
    }

    var body: some View {
        if let summary {
            FocusSummaryView(habit: habit, summary: summary, onClose: onClose)
        } else {
            sessionBody
        }
    }

    private var sessionBody: some View {
        VStack(spacing: 24) {
            HStack {
                Button {
                    showingExitConfirm = true
                } label: {
                    Image(systemName: "xmark")
                        .font(.body.weight(.medium))
                        .foregroundStyle(.secondary)
                        .frame(width: 44, height: 44)
                        .background(Color.secondary.opacity(0.12), in: Circle())
                }
                // Düz stil: simge uygulamanın mavi tonunu almasın, koyu modda da okunsun.
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Oturumu kapat"))
                Spacer()
                Label {
                    Text(verbatim: habit.name).font(.headline).lineLimit(1)
                } icon: {
                    Image(systemName: habit.icon).foregroundStyle(.green)
                }
                Spacer()
                Button {
                    showingNote = true
                } label: {
                    Image(systemName: note.isEmpty ? "square.and.pencil" : "note.text")
                        .font(.body.weight(.medium))
                        .foregroundStyle(note.isEmpty ? Color.secondary : Color.green)
                        .frame(width: 44, height: 44)
                        .background(Color.secondary.opacity(0.12), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Not ekle"))
            }

            Spacer()
            ring
            Spacer()
            if showsBreakSuggestion {
                breakSuggestion
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
            controls
        }
        .padding(24)
        .animation(.easeInOut(duration: 0.3), value: showsBreakSuggestion)
        .disabled(isFinishing)
        .onAppear(perform: begin)
        .onDisappear(perform: tearDown)
        .onChange(of: scenePhase) { _, phase in
            guard !isFinishing else { return }
            if phase == .active {
                reconcile()
            } else {
                if isRunning { tick() }
                persist()
            }
        }
        .sheet(isPresented: $showingNote, onDismiss: persist) {
            FocusNoteSheet(note: $note)
        }
        .alert("Süre doldu", isPresented: $showingTimeUp) {
            Button("Devam et") { continueAfterTimeUp() }
            Button("Bitir") { finish(completed: true) }
        } message: {
            Text("Harika iş. Devam etmek ister misin?")
        }
        .alert("Oturumu bitir?", isPresented: $showingExitConfirm) {
            Button("Devam et", role: .cancel) {}
            Button("Bitir", role: .destructive) { finish(completed: false) }
        } message: {
            Text("O ana kadar çalıştığın süre kaydedilecek.")
        }
    }

    private var ring: some View {
        ZStack {
            Circle()
                .stroke(accent.opacity(0.15), lineWidth: 16)
            if !isOnBreak {
                Circle()
                    .trim(from: 0, to: timerState.progress)
                    .stroke(accent, style: StrokeStyle(lineWidth: 16, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.linear(duration: 1), value: timerState.progress)
            }
            VStack(spacing: 8) {
                if isOnBreak {
                    Image(systemName: "leaf.fill")
                        .font(.system(size: 44))
                        .foregroundStyle(.teal)
                    Text("Mola zamanı").font(.title3.weight(.medium))
                    Text(verbatim: Self.format(breakSeconds))
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("breakTime")
                    if breakSuggestions {
                        Group {
                            if FocusCoach.breakRanLong(breakSeconds: breakSeconds, breaksTaken: finishedBreakSeconds.count) {
                                Text("Mola \(suggestedBreakMinutes) dakikayı geçti. Hazırsan devam edelim.")
                            } else {
                                Text("Önerilen mola: \(suggestedBreakMinutes) dakika")
                            }
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)
                    }
                } else {
                    Text(verbatim: timeText)
                        .font(.system(size: 56, weight: .thin, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(accent)
                        .contentTransition(.numericText())
                        .accessibilityIdentifier("focusTime")
                    Text(statusText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .padding(.horizontal, 16)
        .animation(.easeInOut(duration: 0.3), value: isOnBreak)
    }

    /// Uzun süre aralıksız çalışınca çıkan nazik hatırlatma.
    private var breakSuggestion: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: "leaf.fill").foregroundStyle(.teal)
            Text("\((timerState.workedSeconds - workedAtLastBreak) / 60) dakikadır aralıksız çalışıyorsun. \(suggestedBreakMinutes) dakikalık bir mola iyi gelir.")
                .font(.footnote)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button("Sonra") {
                workedAtLastBreak = timerState.workedSeconds
                persist()
            }
            .font(.footnote.weight(.medium))
            .buttonStyle(.bordered)
            .accessibilityIdentifier("breakSuggestionLater")
        }
        .padding(12)
        .background(Color.teal.opacity(0.12), in: RoundedRectangle(cornerRadius: 16))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("breakSuggestion")
    }

    @ViewBuilder
    private var controls: some View {
        if isOnBreak {
            VStack(spacing: 12) {
                Button {
                    endBreak()
                } label: {
                    Text("Devam etmeye hazırım").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(.green)

                Button {
                    finish(completed: true)
                } label: {
                    Text("Tamamladım").frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(.green)
            }
            .controlSize(.large)
        } else {
            VStack(spacing: 12) {
                HStack(spacing: 12) {
                    Button {
                        finish(completed: true)
                    } label: {
                        Text("Tamamladım").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.green)

                    Button {
                        togglePause()
                    } label: {
                        Image(systemName: isRunning ? "pause.fill" : "play.fill")
                            .frame(width: 44)
                    }
                    .buttonStyle(.bordered)
                    .accessibilityLabel(isRunning ? Text("Duraklat") : Text("Sürdür"))
                }
                Button {
                    startBreak()
                } label: {
                    Label("Mola ver", systemImage: "leaf").frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(.teal)
            }
            .controlSize(.large)
        }
    }

    // MARK: Yaşam döngüsü

    private func begin() {
        guard !hasStarted else { return }
        hasStarted = true
        if let restoring {
            restore(restoring)
            return
        }
        startedAt = Date()
        FocusBridge.clear()
        if !timerState.isStopwatch { requestNotificationPermissionIfNeeded() }
        startTicker()
        LiveActivityManager.shared.start(habitName: habit.name, habitIcon: habit.icon, state: liveState(.running))
        persist()
    }

    /// Kapanmış bir oturumu sürdürür. Kilit ekranındaki sayaç hâlâ duruyorsa onunla
    /// eşitlenir (uygulama kapalıyken de saymıştır); yoksa son kayıttan, duraklatılmış açılır.
    private func restore(_ snapshot: FocusSnapshot) {
        let now = Date()
        let live = LiveActivityManager.shared.adoptExisting(habitName: habit.name)
        startedAt = snapshot.startedAt
        note = snapshot.note
        workedAtLastBreak = snapshot.workedAtLastBreak
        finishedBreakSeconds = (live == nil
            ? snapshot.breakSeconds(endedAt: snapshot.savedAt)
            : snapshot.finishedBreakSeconds) + FocusBridge.pendingBreakSeconds
        FocusBridge.clear()

        if let live {
            timerState.sync(from: live, now: now)
            if live.phase == .onBreak {
                startBreak(startedAt: live.pausedAt ?? now, pushLiveActivity: false)
            } else if live.pausedAt == nil, live.phase != .paused {
                startTicker()
                tick()
            }
        } else {
            LiveActivityManager.shared.start(habitName: habit.name, habitIcon: habit.icon, state: liveState(.paused))
        }
        persist()
    }

    /// Oturumun o anki hâlini diske yazar; uygulama kapanırsa buradan kurtarılır.
    private func persist() {
        guard FocusRecovery.isEnabled, hasStarted, !isFinishing, summary == nil else { return }
        ticksSinceSave = 0
        FocusRecovery.store(FocusSnapshot(
            habitID: habit.id,
            habitName: habit.name,
            startedAt: startedAt,
            timer: timerState,
            isOnBreak: isOnBreak,
            breakStartedAt: breakStartedAt,
            finishedBreakSeconds: finishedBreakSeconds,
            workedAtLastBreak: workedAtLastBreak,
            note: note,
            savedAt: Date()
        ))
    }

    /// Süre dolunca kilit ekranında haber verebilmek için bildirim izni gerekir.
    /// Yalnızca hiç sorulmadıysa sorulur; izin gelince bitiş bildirimi kurulur.
    private func requestNotificationPermissionIfNeeded() {
        guard !ProcessInfo.processInfo.arguments.contains("-uiTesting") else { return }
        Task {
            let center = UNUserNotificationCenter.current()
            guard await center.notificationSettings().authorizationStatus == .notDetermined else { return }
            let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
            if granted, isRunning, !isOnBreak {
                LiveActivityManager.shared.update(liveState(timerState.isOverrun ? .overrun : .running))
            }
        }
    }

    private func tearDown() {
        stopTicker()
        LiveActivityManager.shared.end()
    }

    // MARK: Sayaç

    /// Her saniye çalışır. Hangi sayacın ilerleyeceğine duruma göre karar verir.
    private func startTicker() {
        ticker?.invalidate()
        isRunning = true
        runAnchor = Date().addingTimeInterval(-Double(timerState.anchorOffset))
        ticker = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
            MainActor.assumeIsolated { tick() }
        }
    }

    private func startBreakTicker() {
        ticker?.invalidate()
        ticker = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
            MainActor.assumeIsolated { tick() }
        }
    }

    private func stopTicker() {
        ticker?.invalidate()
        ticker = nil
        isRunning = false
    }

    private func tick() {
        let now = Date()
        if isOnBreak {
            if let breakStartedAt {
                breakSeconds = max(0, Int(now.timeIntervalSince(breakStartedAt)))
            }
            return
        }
        guard isRunning, let runAnchor else { return }
        if timerState.advance(runAnchor: runAnchor, now: now) {
            stopTicker()
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            showingTimeUp = true
            persist()
            return
        }
        ticksSinceSave += 1
        if ticksSinceSave >= 5 { persist() }
    }

    private func togglePause() {
        if isRunning {
            tick()
            stopTicker()
            LiveActivityManager.shared.update(liveState(.paused))
        } else {
            startTicker()
            LiveActivityManager.shared.update(liveState(.running))
        }
        persist()
    }

    private func continueAfterTimeUp() {
        timerState.isOverrun = true
        startTicker()
        LiveActivityManager.shared.update(liveState(.overrun))
        persist()
    }

    // MARK: Mola

    private func startBreak(startedAt: Date = Date(), pushLiveActivity: Bool = true) {
        if isRunning { tick() }
        stopTicker()
        breakStartedAt = startedAt
        breakSeconds = max(0, Int(Date().timeIntervalSince(startedAt)))
        isOnBreak = true
        if pushLiveActivity {
            LiveActivityManager.shared.update(liveState(.onBreak))
        }
        startBreakTicker()
        persist()
    }

    private func endBreak() {
        recordBreak(until: Date())
        isOnBreak = false
        workedAtLastBreak = timerState.workedSeconds
        startTicker()
        LiveActivityManager.shared.update(liveState(.running))
        persist()
    }

    /// Kilit ekranından moladan çıkılmış: süresi oradan zaten bildirildi, burada kaydedilmez.
    private func exitBreakSilently() {
        breakStartedAt = nil
        breakSeconds = 0
        isOnBreak = false
        workedAtLastBreak = timerState.workedSeconds
    }

    private func recordBreak(until now: Date) {
        if let breakStartedAt {
            finishedBreakSeconds.append(max(0, Int(now.timeIntervalSince(breakStartedAt))))
        }
        breakStartedAt = nil
        breakSeconds = 0
    }

    // MARK: Kilit ekranıyla eşitleme

    /// Uygulama öne geldiğinde: kilit ekranındaki düğmelerle yapılanları ekrana yansıtır.
    private func reconcile() {
        let queued = FocusBridge.pendingBreakSeconds
        if !queued.isEmpty {
            FocusBridge.pendingBreakSeconds = []
            finishedBreakSeconds.append(contentsOf: queued)
        }

        let live = LiveActivityManager.shared.currentState
        let now = Date()

        if FocusBridge.pendingSessionEnd {
            FocusBridge.pendingSessionEnd = false
            catchUpBeforeFinish(live: live, now: now)
            finish(completed: false)
            return
        }

        guard let live else {
            tick()
            return
        }
        switch FocusTimerState.reconcileAction(live: live, isOnBreak: isOnBreak, isRunning: isRunning, now: now) {
        case .none:
            tick()
        case .enterBreak(let startedAt):
            timerState.sync(from: live, now: now)
            startBreak(startedAt: startedAt, pushLiveActivity: false)
        case .freeze:
            stopTicker()
            timerState.sync(from: live, now: now)
        case .run:
            if isOnBreak { exitBreakSilently() }
            // Süre dolmuş ve soru ekranda bekliyorsa sayaç yeniden başlatılmaz.
            guard !showingTimeUp else { return }
            stopTicker()
            timerState.sync(from: live, now: now)
            startTicker()
            tick()
        }
    }

    private func catchUpBeforeFinish(live: FocusActivityAttributes.ContentState?, now: Date) {
        timerState.catchUp(live: live, runAnchor: runAnchor, isRunning: isRunning, now: now)
        guard let live else { return }
        if live.phase == .onBreak, let breakStart = live.pausedAt {
            if !isOnBreak {
                isOnBreak = true
                breakStartedAt = breakStart
            }
        } else if isOnBreak, live.pausedAt == nil {
            exitBreakSilently()
        }
    }

    private func liveState(_ phase: FocusActivityAttributes.Phase) -> FocusActivityAttributes.ContentState {
        timerState.liveState(phase, now: Date())
    }

    // MARK: Bitiş

    private func finish(completed: Bool) {
        guard !isFinishing else { return }
        isFinishing = true
        showingTimeUp = false
        showingExitConfirm = false

        let now = Date()
        if isOnBreak {
            recordBreak(until: now)
            isOnBreak = false
        } else if isRunning {
            tick()
        }
        stopTicker()

        let session = FocusSessionRecorder.save(
            habit: habit,
            startedAt: startedAt,
            endedAt: now,
            timer: timerState,
            breakSeconds: finishedBreakSeconds,
            completed: completed,
            note: note,
            in: context
        )
        // Kullanıcı açtıysa çalışılan süre Sağlık'a farkındalık dakikası olarak yazılır.
        let minutes = session.actualMinutes
        Task { await HealthWriter.recordFocus(endedAt: now, actualMinutes: minutes) }
        FocusBridge.clear()
        FocusRecovery.clear()
        LiveActivityManager.shared.end()
        WidgetCenter.shared.reloadAllTimelines()

        // "Tamamladım" küçük bir kutlamayla biter; erken çıkışta ekran doğrudan kapanır.
        guard completed else {
            onClose()
            return
        }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        summary = FocusSummary(
            minutes: session.actualMinutes,
            breakCount: session.breakCount,
            breakMinutes: session.breakMinutes,
            totalMinutes: FocusSession.totalMinutes(for: habit.id, in: context),
            note: session.note
        )
    }

    static func format(_ seconds: Int) -> String {
        if seconds >= 3600 {
            return String(format: "%d:%02d:%02d", seconds / 3600, (seconds % 3600) / 60, seconds % 60)
        }
        return String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }
}

/// Oturum sırasında akla geleni unutmadan yazmak için küçük not alanı. Sayaç durmaz.
private struct FocusNoteSheet: View {
    @Binding var note: String
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            TextEditor(text: $note)
                .focused($focused)
                .padding(.horizontal, 12)
                .accessibilityIdentifier("focusNoteField")
                .navigationTitle("Hızlı not")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Bitti") { dismiss() }
                    }
                }
                .onAppear { focused = true }
        }
        .presentationDetents([.medium])
    }
}

/// Biten oturumun özeti.
struct FocusSummary: Equatable {
    let minutes: Int
    let breakCount: Int
    let breakMinutes: Int
    /// Bu alışkanlığa bugüne kadar verilen toplam süre (bu oturum dahil).
    let totalMinutes: Int
    let note: String

    static func durationText(minutes: Int) -> String {
        Duration.seconds(minutes * 60).formatted(.units(allowed: [.hours, .minutes], width: .wide))
    }
}

/// "Tamamladım" sonrası küçük kutlama: ne kadar çalışıldı, kaç mola verildi, not.
private struct FocusSummaryView: View {
    let habit: Habit
    let summary: FocusSummary
    let onClose: () -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var burst = false
    @State private var addedToJournal = false

    var body: some View {
        VStack(spacing: 20) {
            Spacer()
            ZStack {
                if !reduceMotion {
                    ForEach(0..<8, id: \.self) { index in
                        let angle = Double(index) / 8 * 2 * Double.pi
                        Image(systemName: "leaf.fill")
                            .font(.title3)
                            .foregroundStyle(.green.opacity(0.7))
                            .rotationEffect(.radians(angle + Double.pi / 2))
                            .offset(x: burst ? cos(angle) * 110 : 0, y: burst ? sin(angle) * 110 : 0)
                            .opacity(burst ? 0 : 1)
                    }
                }
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 88))
                    .foregroundStyle(.green)
                    .scaleEffect(burst || reduceMotion ? 1 : 0.6)
            }
            .frame(height: 160)
            .accessibilityHidden(true)

            Text("Harika iş!")
                .font(.largeTitle.weight(.semibold))
                .accessibilityIdentifier("focusSummaryTitle")
            if summary.minutes > 0 {
                Text("\(habit.name) için \(FocusSummary.durationText(minutes: summary.minutes)) odaklandın.")
                    .font(.title3)
                    .multilineTextAlignment(.center)
            }

            VStack(alignment: .leading, spacing: 10) {
                if summary.breakCount > 0 {
                    Label {
                        Text("\(summary.breakCount) mola, toplam \(FocusSummary.durationText(minutes: summary.breakMinutes))")
                    } icon: {
                        Image(systemName: "leaf").foregroundStyle(.teal)
                    }
                }
                if summary.totalMinutes > summary.minutes {
                    Label {
                        Text("Bu alışkanlığa toplam \(FocusSummary.durationText(minutes: summary.totalMinutes))")
                    } icon: {
                        Image(systemName: "timer").foregroundStyle(.green)
                    }
                }
                if !summary.note.isEmpty {
                    Label {
                        Text(verbatim: summary.note)
                    } icon: {
                        Image(systemName: "note.text").foregroundStyle(.secondary)
                    }
                    Button {
                        JournalActions.append(
                            String(localized: "Odak notu (\(habit.name)): \(summary.note)"),
                            in: context
                        )
                        addedToJournal = true
                    } label: {
                        Label {
                            addedToJournal ? Text("Günlüğe eklendi") : Text("Günlüğe ekle")
                        } icon: {
                            Image(systemName: addedToJournal ? "checkmark" : "book")
                        }
                    }
                    .buttonStyle(.bordered)
                    .disabled(addedToJournal)
                    .accessibilityIdentifier("focusNoteToJournal")
                }
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 4)

            Spacer()
            Button {
                onClose()
            } label: {
                Text("Kapat").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(.green)
            .controlSize(.large)
            .accessibilityIdentifier("focusSummaryClose")
        }
        .padding(24)
        .onAppear {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.6)) { burst = true }
        }
    }
}
