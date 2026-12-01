import Foundation
import UserNotifications

/// Alışkanlık hatırlatıcılarını telefonun kendi yerel bildirimleriyle kurar.
/// Sunucu yok: bildirimi telefon kendisi, internet olmadan da gösterir.
enum ReminderScheduler {
    static func identifier(for habitID: UUID) -> String {
        "habit-\(habitID.uuidString)"
    }

    /// Her gün verilen saatte tekrar eden bildirim isteği.
    static func makeRequest(habitID: UUID, name: String, hour: Int, minute: Int) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = name
        content.body = String(localized: "Bugünkü alışkanlığını işaretlemeyi unutma.")
        content.sound = .default

        var components = DateComponents()
        components.hour = hour
        components.minute = minute
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)

        return UNNotificationRequest(identifier: identifier(for: habitID), content: content, trigger: trigger)
    }

    /// İzin ister. Kullanıcı reddederse false döner.
    static func requestAuthorization() async -> Bool {
        do {
            return try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
        } catch {
            return false
        }
    }

    /// Alışkanlığın hatırlatıcısını modeldeki saate göre kurar ya da kaldırır.
    static func sync(_ habit: Habit) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [identifier(for: habit.id)])
        guard !habit.isArchived, let hour = habit.reminderHour, let minute = habit.reminderMinute else { return }
        center.add(makeRequest(habitID: habit.id, name: habit.name, hour: hour, minute: minute))
    }

    static func cancel(habitID: UUID) {
        UNUserNotificationCenter.current()
            .removePendingNotificationRequests(withIdentifiers: [identifier(for: habitID)])
    }

    /// Artık var olmayan ya da hatırlatıcısı kapatılmış alışkanlıklara ait bildirim kimlikleri.
    static func staleIdentifiers(pending: [String], wanted: Set<String>) -> [String] {
        pending.filter { $0.hasPrefix("habit-") && !wanted.contains($0) }
    }

    /// Bütün hatırlatıcıları veritabanındaki duruma getirir. iCloud'dan başka bir
    /// cihazın değişiklikleri geldiğinde çağrılır: bildirimler cihaza özeldir,
    /// bu yüzden her cihaz kendi bildirimlerini kendisi kurar.
    static func syncAll(_ habits: [Habit]) async {
        let center = UNUserNotificationCenter.current()
        let withReminder = habits.filter { !$0.isArchived && $0.reminderHour != nil && $0.reminderMinute != nil }
        let wanted = Set(withReminder.map { identifier(for: $0.id) })

        let pending = await center.pendingNotificationRequests().map(\.identifier)
        center.removePendingNotificationRequests(withIdentifiers: staleIdentifiers(pending: pending, wanted: wanted))

        guard !withReminder.isEmpty else { return }
        // Bu cihazda izin hiç sorulmadıysa şimdi sorulur (uygulama öndeyken görünür).
        if await center.notificationSettings().authorizationStatus == .notDetermined {
            _ = await requestAuthorization()
        }
        for habit in withReminder {
            guard let hour = habit.reminderHour, let minute = habit.reminderMinute else { continue }
            try? await center.add(makeRequest(habitID: habit.id, name: habit.name, hour: hour, minute: minute))
        }
    }
}
