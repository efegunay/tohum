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
}
