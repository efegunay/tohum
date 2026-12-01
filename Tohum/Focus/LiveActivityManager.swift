import Foundation
import ActivityKit

/// Odak oturumunun kilit ekranı / Dynamic Island görünümünü başlatır, günceller, kapatır.
@MainActor
final class LiveActivityManager {
    static let shared = LiveActivityManager()
    private init() {}

    private var activityID: String?

    /// Ekran testlerinde kilit ekranı görünümü açılmaz; testler arasında artık bırakmasın.
    private var isEnabled: Bool {
        !ProcessInfo.processInfo.arguments.contains("-uiTesting")
            && ActivityAuthorizationInfo().areActivitiesEnabled
    }

    /// O an kilit ekranında görünen durum (varsa).
    var currentState: FocusActivityAttributes.ContentState? {
        Activity<FocusActivityAttributes>.activities.first?.content.state
    }

    func start(habitName: String, habitIcon: String, state: FocusActivityAttributes.ContentState) {
        guard isEnabled else { return }
        endAll()
        do {
            let activity = try Activity.request(
                attributes: FocusActivityAttributes(habitName: habitName, habitIcon: habitIcon),
                content: .init(state: state, staleDate: nil)
            )
            activityID = activity.id
        } catch {
            activityID = nil
        }
    }

    /// Uygulama kapanıp açıldıktan sonra kilit ekranında kalmış görünümü sahiplenir.
    func adoptExisting() -> FocusActivityAttributes.ContentState? {
        guard isEnabled, let live = Activity<FocusActivityAttributes>.activities.first else { return nil }
        activityID = live.id
        return live.content.state
    }

    func update(_ state: FocusActivityAttributes.ContentState) {
        guard let id = activityID else { return }
        Task {
            for live in Activity<FocusActivityAttributes>.activities where live.id == id {
                await live.update(.init(state: state, staleDate: nil))
            }
        }
    }

    func end() {
        activityID = nil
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
