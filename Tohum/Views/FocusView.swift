import SwiftUI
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
    @Environment(\.dismiss) private var dismiss
    @State private var mode: FocusMode?

    var body: some View {
        if let mode {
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

    init(habit: Habit, mode: FocusMode, onClose: @escaping () -> Void) {
        self.habit = habit
        self.onClose = onClose
        switch mode {
        case .timer(let minutes):
            _timerState = State(initialValue: .countdown(minutes: minutes))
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

    var body: some View {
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
                Color.clear.frame(width: 44, height: 44)
            }

            Spacer()
            ring
            Spacer()
            controls
        }
        .padding(24)
        .disabled(isFinishing)
        .onAppear(perform: begin)
        .onDisappear(perform: tearDown)
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active, !isFinishing else { return }
            reconcile()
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
        startedAt = Date()
        FocusBridge.clear()
        startTicker()
        LiveActivityManager.shared.start(habitName: habit.name, habitIcon: habit.icon, state: liveState(.running))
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
        }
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
    }

    private func continueAfterTimeUp() {
        timerState.isOverrun = true
        startTicker()
        LiveActivityManager.shared.update(liveState(.overrun))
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
    }

    private func endBreak() {
        recordBreak(until: Date())
        isOnBreak = false
        startTicker()
        LiveActivityManager.shared.update(liveState(.running))
    }

    /// Kilit ekranından moladan çıkılmış: süresi oradan zaten bildirildi, burada kaydedilmez.
    private func exitBreakSilently() {
        breakStartedAt = nil
        breakSeconds = 0
        isOnBreak = false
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
            in: context
        )
        // Kullanıcı açtıysa çalışılan süre Sağlık'a farkındalık dakikası olarak yazılır.
        let minutes = session.actualMinutes
        Task { await HealthWriter.recordFocus(endedAt: now, actualMinutes: minutes) }
        FocusBridge.clear()
        LiveActivityManager.shared.end()
        WidgetCenter.shared.reloadAllTimelines()
        onClose()
    }

    static func format(_ seconds: Int) -> String {
        if seconds >= 3600 {
            return String(format: "%d:%02d:%02d", seconds / 3600, (seconds % 3600) / 60, seconds % 60)
        }
        return String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }
}
