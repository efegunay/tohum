import Foundation
import ActivityKit

/// Odak oturumunun kilit ekranı / Dynamic Island görünümünü başlatır, günceller, kapatır.
@MainActor
final class LiveActivityManager {
    static let shared = LiveActivityManager()
    private init() {}

    private var activityID: String?
    private var habitName: String?

    /// Çalışan geri sayımda görünüm bitiş anında "eskimiş" sayılır; kilit ekranı
    /// 00:00'da donmuş sayaç yerine "Süre doldu" gösterir.
    static func staleDate(for state: FocusActivityAttributes.ContentState) -> Date? {
        FocusEndNotifier.fireDate(for: state)
    }

    /// Ekran testlerinde kilit ekranı görünümü açılmaz; testler arasında artık bırakmasın.
    private var isEnabled: Bool {
        !ProcessInfo.processInfo.arguments.contains("-uiTesting")
            && ActivityAuthorizationInfo().areActivitiesEnabled
    }

    /// O an kilit ekranında görünen durum (varsa). Sistemin bitirdiği (8 saat sonra) ya da
    /// eskimiş görünüm sayılmaz: onunla kurtarılan oturum saatlerce sahte süre yazardı.
    var currentState: FocusActivityAttributes.ContentState? {
        Activity<FocusActivityAttributes>.activities.first { $0.activityState == .active }?.content.state
    }

    func start(habitName: String, habitIcon: String, state: FocusActivityAttributes.ContentState) {
        self.habitName = habitName
        FocusEndNotifier.sync(state, habitName: habitName)
        guard isEnabled else { return }
        endAll()
        do {
            let activity = try Activity.request(
                attributes: FocusActivityAttributes(habitName: habitName, habitIcon: habitIcon),
                content: .init(state: state, staleDate: Self.staleDate(for: state))
            )
            activityID = activity.id
        } catch {
            activityID = nil
        }
    }

    /// Uygulama kapanıp açıldıktan sonra kilit ekranında kalmış görünümü sahiplenir.
    func adoptExisting(habitName: String) -> FocusActivityAttributes.ContentState? {
        self.habitName = habitName
        guard isEnabled, let live = Activity<FocusActivityAttributes>.activities.first else { return nil }
        activityID = live.id
        return live.content.state
    }

    func update(_ state: FocusActivityAttributes.ContentState) {
        FocusEndNotifier.sync(state, habitName: habitName)
        guard let id = activityID else { return }
        Task {
            for live in Activity<FocusActivityAttributes>.activities where live.id == id {
                await live.update(.init(state: state, staleDate: Self.staleDate(for: state)))
            }
        }
    }

    func end() {
        FocusEndNotifier.cancel()
        activityID = nil
        habitName = nil
        endAll()
    }

    /// Sahipsiz kalmış olanlar dahil, şu an açık olan tüm odak görünümlerini kapatır.
    /// Kimlikler hemen alınır; böylece hemen ardından başlatılan yeni görünüm kapanmaz.
    func endAll() {
        let ids = Set(Activity<FocusActivityAttributes>.activities.map(\.id))
        guard !ids.isEmpty else { return }
        Task {
            for live in Activity<FocusActivityAttributes>.activities where ids.contains(live.id) {
                await live.end(nil, dismissalPolicy: .immediate)
            }
        }
    }
}
