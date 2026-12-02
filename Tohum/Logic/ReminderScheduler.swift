import Foundation
import UserNotifications
import SwiftData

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

    /// iOS bir uygulamanın en fazla 64 bekleyen bildirimine izin verir; fazlası sessizce
    /// düşer. Akşam özeti (bugün + yarın) ve odak bitişi için pay bırakılır.
    static let budget = 56

    /// Hatırlatıcısı olan bir alışkanlık. `weekdays` nil: her gün.
    struct Reminder: Equatable {
        let habitID: UUID
        let name: String
        let hour: Int
        let minute: Int
        let weekdays: Set<Int>?

        init(habitID: UUID, name: String, hour: Int, minute: Int, weekdays: Set<Int>?) {
            self.habitID = habitID
            self.name = name
            self.hour = hour
            self.minute = minute
            self.weekdays = weekdays
        }

        init?(_ habit: Habit) {
            guard !habit.isArchived, let hour = habit.reminderHour, let minute = habit.reminderMinute else { return nil }
            var weekdays: Set<Int>?
            if case .days(let days) = habit.schedule, !days.isEmpty { weekdays = days }
            self.init(habitID: habit.id, name: habit.name, hour: hour, minute: minute, weekdays: weekdays)
        }
    }

    /// Kurulacak bütün hatırlatma bildirimleri. Sığıyorsa her alışkanlık kendi bildirimini
    /// (düğmeleriyle) alır. Sığmıyorsa aynı saatteki alışkanlıklar tek bildirimde toplanır;
    /// o da yetmezse gün ayrımı kalkar, en son saat başına bir bildirim kalır.
    static func plan(_ reminders: [Reminder], budget: Int = budget) -> [UNNotificationRequest] {
        let single = reminders.flatMap { r in
            requests(habitID: r.habitID, name: r.name, hour: r.hour, minute: r.minute,
                     schedule: .days(weekdays: r.weekdays ?? []))
        }
        if single.count <= budget { return single }

        struct Slot: Hashable { let hour: Int; let minute: Int; let weekdays: Set<Int>? }
        func grouped(_ groups: [Slot: [Reminder]]) -> [UNNotificationRequest] {
            groups.keys.sorted { ($0.hour, $0.minute) < ($1.hour, $1.minute) }.flatMap { slot -> [UNNotificationRequest] in
                let members = groups[slot] ?? []
                if members.count == 1, let only = members.first {
                    return Self.requests(habitID: only.habitID, name: only.name, hour: slot.hour, minute: slot.minute,
                                         schedule: .days(weekdays: slot.weekdays ?? []))
                }
                let days = slot.weekdays.map { $0.sorted().map(Optional.some) } ?? [nil]
                return days.map { groupRequest(members.map(\.name), hour: slot.hour, minute: slot.minute, weekday: $0) }
            }
        }

        // 1) Aynı saat ve aynı günler: tek bildirim.
        let sameDays = grouped(Dictionary(grouping: reminders) { Slot(hour: $0.hour, minute: $0.minute, weekdays: $0.weekdays) })
        if sameDays.count <= budget { return sameDays }
        // 2) Aynı saat, gün ayrımı yok: her gün tek bildirim.
        let sameTime = grouped(Dictionary(grouping: reminders) { Slot(hour: $0.hour, minute: $0.minute, weekdays: nil) })
        if sameTime.count <= budget { return sameTime }
        // 3) Saat başına bir bildirim (en fazla 24), o saatteki en erken dakikada.
        let byHour = Dictionary(grouping: reminders, by: \.hour)
        var hourly: [Slot: [Reminder]] = [:]
        for (hour, members) in byHour {
            hourly[Slot(hour: hour, minute: members.map(\.minute).min() ?? 0, weekdays: nil)] = members
        }
        return Array(grouped(hourly).prefix(budget))
    }

    /// Birden çok alışkanlığı tek bildirimde hatırlatır. Düğmeler tek alışkanlığa bağlı
    /// olduğundan bu bildirimde düğme yoktur; dokununca uygulama açılır.
    static func groupRequest(_ names: [String], hour: Int, minute: Int, weekday: Int?) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = String(localized: "\(names.count) alışkanlık seni bekliyor")
        content.body = names.formatted(.list(type: .and))
        content.sound = .default
        var components = DateComponents()
        components.hour = hour
        components.minute = minute
        components.weekday = weekday
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
        let id = String(format: "habit-group-%02d%02d", hour, minute) + (weekday.map { "-\($0)" } ?? "")
        return UNNotificationRequest(identifier: id, content: content, trigger: trigger)
    }

    /// Bir alışkanlığın hatırlatıcısı değişti: bütün plan yeniden kurulur, çünkü
    /// bildirim sınırı yüzünden alışkanlıklar ortak bildirimlerde toplanmış olabilir.
    /// Kaydedilmemiş değişiklikler de görülsün diye alışkanlığın kendi bağlamı kullanılır.
    @MainActor
    static func sync(_ habit: Habit) {
        let id = habit.id
        guard let context = habit.modelContext else {
            cancel(habitID: id)
            return
        }
        resync(in: context)
    }

    /// Alışkanlık silindi ya da arşivlendi.
    @MainActor
    static func resync(in context: ModelContext) {
        let reminders = HabitActions.activeHabits(in: context).compactMap(Reminder.init)
        Task { await apply(reminders) }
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
        await apply(habits.compactMap(Reminder.init))
    }

    static func apply(_ reminders: [Reminder]) async {
        let center = UNUserNotificationCenter.current()
        let planned = plan(reminders)
        let wanted = Set(planned.map(\.identifier))

        let pending = await center.pendingNotificationRequests().map(\.identifier)
        center.removePendingNotificationRequests(withIdentifiers: staleIdentifiers(pending: pending, wanted: wanted))

        guard !planned.isEmpty else { return }
        // Bu cihazda izin hiç sorulmadıysa şimdi sorulur (uygulama öndeyken görünür).
        if await center.notificationSettings().authorizationStatus == .notDetermined {
            _ = await requestAuthorization()
        }
        // Aynı kimlikle eklemek eskisinin yerine geçer.
        for request in planned {
            try? await center.add(request)
        }
    }
}
