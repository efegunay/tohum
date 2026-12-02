import AppIntents
import ActivityKit

// Kilit ekranı ve Dynamic Island'daki düğmeler. Uygulamayı açmadan çalışırlar.

/// Mola ↔ Devam. Çalışıyorsa molaya geçer, donmuşsa kaldığı yerden sürdürür.
struct ToggleFocusIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Mola / Devam"

    @MainActor
    func perform() async throws -> some IntentResult {
        guard let activity = Activity<FocusActivityAttributes>.activities.first else {
            return .result()
        }
        let (newState, finishedBreak) = activity.content.state.toggled(at: Date())
        if let finishedBreak {
            FocusBridge.appendPendingBreakSeconds(finishedBreak)
        }
        // Kilit ekranından duraklatınca bitiş bildirimi silinir, sürdürünce yeni bitişe kurulur.
        FocusEndNotifier.sync(newState, habitName: activity.attributes.habitName)
        await activity.update(ActivityContent(state: newState, staleDate: FocusEndNotifier.fireDate(for: newState)))
        return .result()
    }
}

/// Oturumu bitirir: uygulamayı öne getirir ve bir not bırakır; kaydı odak ekranı yapar.
struct EndFocusIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Bitir"
    static var openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        FocusBridge.pendingSessionEnd = true
        return .result()
    }
}
