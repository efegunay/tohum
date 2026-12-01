import Foundation
import UserNotifications

/// Sağlık verisiyle kendiliğinden işaretlenen bir alışkanlık.
struct HealthGoalReached: Equatable {
    let habitID: UUID
    let name: String
    let metric: HealthMetric
    let target: Double
}

/// Uygulama kapalıyken bir Sağlık hedefi dolduğunda yerel bildirim gönderir.
/// Varsayılan olarak kapalıdır; kullanıcı alışkanlık formundan açar.
enum HealthGoalNotifier {
    /// Ayar bu cihaza özeldir (bildirimler de öyle).
    static let defaultsKey = "healthGoalNotifications"

    static var isEnabled: Bool { UserDefaults.standard.bool(forKey: defaultsKey) }

    /// Aynı alışkanlık için aynı gün yalnızca bir bildirim olsun diye kimlik günü de içerir.
    static func identifier(habitID: UUID, day: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: day)
        return String(format: "health-goal-%@-%04d%02d%02d", habitID.uuidString, parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    static func makeRequest(for goal: HealthGoalReached, now: Date = Date()) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = goal.name
        let amount = goal.metric.amountText(goal.target)
        content.body = String(localized: "Bugünkü hedefine ulaştın: \(amount). Alışkanlığın işaretlendi.")
        content.sound = .default
        return UNNotificationRequest(identifier: identifier(habitID: goal.habitID, day: now), content: content, trigger: nil)
    }

    static func notify(_ goal: HealthGoalReached, now: Date = Date()) async {
        guard isEnabled else { return }
        let center = UNUserNotificationCenter.current()
        guard await center.notificationSettings().authorizationStatus == .authorized else { return }
        try? await center.add(makeRequest(for: goal, now: now))
    }
}
