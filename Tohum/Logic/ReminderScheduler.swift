import Foundation
import UserNotifications

/// Alışkanlık hatırlatıcılarını telefonun kendi yerel bildirimleriyle kurar.
/// Sunucu yok: bildirimi telefon kendisi, internet olmadan da gösterir.
enum ReminderScheduler {
    static func identifier(for habitID: UUID) -> String {
        "habit-\(habitID.uuidString)"
    }

    /// Belirli günlere kurulan hatırlatıcıların kimliği (gün: 1 = Pazar ... 7 = Cumartesi).
    static func identifier(for habitID: UUID, weekday: Int) -> String {
        "habit-\(habitID.uuidString)-\(weekday)"
    }

    /// Bir alışkanlığa ait olabilecek bütün kimlikler (her gün + yedi gün).
    static func allIdentifiers(for habitID: UUID) -> [String] {
        [identifier(for: habitID)] + (1...7).map { identifier(for: habitID, weekday: $0) }
    }

    /// Verilen saatte tekrar eden bildirim isteği: `weekday` yoksa her gün, varsa yalnızca o gün.
    static func makeRequest(habitID: UUID, name: String, hour: Int, minute: Int, weekday: Int? = nil) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = name
        content.body = String(localized: "Bugünkü alışkanlığını işaretlemeyi unutma.")
        content.sound = .default
        // Bildirimde "Tamamladım" ve "Bugünü atla" düğmeleri çıksın.
        content.categoryIdentifier = NotificationActions.category
        content.userInfo = [NotificationActions.habitIDKey: habitID.uuidString]

        var components = DateComponents()
        components.hour = hour
        components.minute = minute
        components.weekday = weekday
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)

        let id = weekday.map { identifier(for: habitID, weekday: $0) } ?? identifier(for: habitID)
        return UNNotificationRequest(identifier: id, content: content, trigger: trigger)
    }

    /// Alışkanlığın planına göre kurulacak istekler: belirli günler seçiliyse gün başına bir tane.
    static func requests(habitID: UUID, name: String, hour: Int, minute: Int, schedule: HabitSchedule) -> [UNNotificationRequest] {
        if case .days(let weekdays) = schedule, !weekdays.isEmpty {
            return weekdays.sorted().map { makeRequest(habitID: habitID, name: name, hour: hour, minute: minute, weekday: $0) }
        }
        return [makeRequest(habitID: habitID, name: name, hour: hour, minute: minute)]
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
        center.removePendingNotificationRequests(withIdentifiers: allIdentifiers(for: habit.id))
        guard !habit.isArchived, let hour = habit.reminderHour, let minute = habit.reminderMinute else { return }
        for request in requests(habitID: habit.id, name: habit.name, hour: hour, minute: minute, schedule: habit.schedule) {
            center.add(request)
        }
    }

    static func cancel(habitID: UUID) {
        UNUserNotificationCenter.current()
            .removePendingNotificationRequests(withIdentifiers: allIdentifiers(for: habitID))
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
        let wanted = Set(withReminder.flatMap { habit in
            requests(habitID: habit.id, name: habit.name, hour: habit.reminderHour ?? 0, minute: habit.reminderMinute ?? 0, schedule: habit.schedule).map(\.identifier)
        })

        let pending = await center.pendingNotificationRequests().map(\.identifier)
        center.removePendingNotificationRequests(withIdentifiers: staleIdentifiers(pending: pending, wanted: wanted))

        guard !withReminder.isEmpty else { return }
        // Bu cihazda izin hiç sorulmadıysa şimdi sorulur (uygulama öndeyken görünür).
        if await center.notificationSettings().authorizationStatus == .notDetermined {
            _ = await requestAuthorization()
        }
        for habit in withReminder {
            guard let hour = habit.reminderHour, let minute = habit.reminderMinute else { continue }
            for request in requests(habitID: habit.id, name: habit.name, hour: hour, minute: minute, schedule: habit.schedule) {
                try? await center.add(request)
            }
        }
    }
}
