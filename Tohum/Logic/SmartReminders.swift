import Foundation
import SwiftData
import UserNotifications
import WidgetKit

/// Hatırlatma bildirimindeki düğmeler: uygulamayı açmadan "Tamamladım" ya da "Bugünü atla".
final class NotificationActions: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationActions()

    static let category = "habitReminder"
    static let doneAction = "habitDone"
    static let skipAction = "habitSkip"
    static let habitIDKey = "habitID"

    /// Uygulama açılırken bir kez çağrılır.
    func register() {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        let done = UNNotificationAction(identifier: Self.doneAction, title: String(localized: "Tamamladım"), options: [])
        let skip = UNNotificationAction(identifier: Self.skipAction, title: String(localized: "Bugünü atla"), options: [])
        center.setNotificationCategories([
            UNNotificationCategory(identifier: Self.category, actions: [done, skip], intentIdentifiers: [], options: [])
        ])
    }

    /// Uygulama öndeyken de hatırlatma görünsün.
    @MainActor
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        // Odak ekranı açıkken süre dolunca uygulama kendisi soruyor; bildirim ikinci kez çıkmasın.
        if notification.request.identifier == FocusEndNotifier.identifier { return [] }
        return [.banner, .sound, .list]
    }

    /// Ana iş parçacığında bitmeli: sistem dönüşte ekran görüntüsünü güncelliyor ve
    /// arka plan iş parçacığından dönülürse uygulama çöküyor.
    @MainActor
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let userInfo = response.notification.request.content.userInfo
        guard let raw = userInfo[Self.habitIDKey] as? String, let id = UUID(uuidString: raw) else { return }
        await Self.apply(action: response.actionIdentifier, habitID: id)
    }

    @MainActor
    private static func apply(action: String, habitID: UUID) async {
        let context = ModelContext(SharedStore.container)
        guard handle(action: action, habitID: habitID, in: context) else { return }
        WidgetCenter.shared.reloadAllTimelines()
        // Son kalan alışkanlık bildirimden işaretlendiyse akşam özeti de gelmesin.
        await EveningNudge.refresh(habits: HabitActions.activeHabits(in: context))
    }

    /// Düğmenin yaptığı iş. Bir şey değiştiyse true döner.
    @discardableResult
    static func handle(action: String, habitID: UUID, in context: ModelContext, now: Date = Date()) -> Bool {
        guard let habit = HabitIntentStore.habit(id: habitID, in: context), habit.kind != .quit else { return false }
        switch action {
        case doneAction:
            guard !HabitActions.isDone(habit, on: now) else { return false }
            HabitActions.toggleToday(habit, in: context, now: now)
            return true
        case skipAction:
            guard !HabitActions.isDone(habit, on: now), !HabitActions.isSkipped(habit, on: now) else { return false }
            return HabitActions.toggleSkipToday(habit, in: context, now: now)
        default:
            return false
        }
    }
}

/// Alışkanlığın genelde işaretlendiği saat: hatırlatma saati önerisi için.
enum ReminderSuggestion {
    static let minimumSamples = 5

    /// Günün dakikası olarak (0...1439) olağan işaretleme saati, beş dakikaya yuvarlanmış.
    /// Yeterli kayıt yoksa nil.
    static func usualMinute(dates: [Date], calendar: Calendar = .current) -> Int? {
        guard dates.count >= minimumSamples else { return nil }
        let minutes = dates.map { date -> Int in
            let parts = calendar.dateComponents([.hour, .minute], from: date)
            return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        }.sorted()
        let median = minutes[minutes.count / 2]
        return min(1435, Int((Double(median) / 5).rounded()) * 5)
    }

    static func text(minute: Int) -> String {
        String(format: "%02d:%02d", minute / 60, minute % 60)
    }
}

/// Akşam özeti: gün bitmeden kalan alışkanlıkları ve tehlikedeki serileri tek bildirimde hatırlatır.
/// Yerel bildirim koşullu atılamadığı için içerik her değişiklikte yeniden kurulur.
enum EveningNudge {
    static let enabledKey = "eveningNudge"
    static let minuteKey = "eveningNudgeMinute"
    static let defaultMinute = 21 * 60
    static let identifierPrefix = "evening-nudge-"
    /// Bu kadar günlük seri "tehlikede" sayılır.
    static let riskStreak = 2

    struct Item: Equatable {
        var name: String
        /// Bugün bekleniyor ve henüz yapılmadı.
        var isPending: Bool
        var streak: Int
    }

    struct Content: Equatable {
        var title: String
        var body: String
    }

    static var isEnabled: Bool { UserDefaults.standard.bool(forKey: enabledKey) }

    static var minute: Int {
        let stored = UserDefaults.standard.object(forKey: minuteKey) as? Int
        return stored ?? defaultMinute
    }

    static func identifier(for day: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: day)
        return String(format: "%@%04d%02d%02d", identifierPrefix, parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// Bildirimin metni. Kalan alışkanlık yoksa nil (bildirim atılmaz).
    static func content(for items: [Item]) -> Content? {
        let pending = items.filter(\.isPending)
        guard !pending.isEmpty else { return nil }
        let atRisk = pending.filter { $0.streak >= riskStreak }.max { $0.streak < $1.streak }

        let names = pending.prefix(3).map(\.name).joined(separator: ", ")
        var body = pending.count > 3
            ? String(localized: "Kalan: \(names) ve \(pending.count - 3) alışkanlık daha.")
            : String(localized: "Kalan: \(names).")
        if let atRisk {
            body += " " + String(localized: "\(atRisk.name) serin \(atRisk.streak) gün; bugün yapmazsan bozulur.")
        }
        return Content(
            title: atRisk == nil ? String(localized: "Günü kapatmadan") : String(localized: "Serin tehlikede"),
            body: body
        )
    }

    /// Bir alışkanlığın verilen gündeki durumu. `assumeUndone`: yarın için, henüz hiçbir şey yapılmamış sayılır.
    static func item(for habit: Habit, on day: Date, assumeUndone: Bool = false, calendar: Calendar = .current) -> Item {
        let doneToday = HabitActions.isDone(habit)
        let expected: Bool
        if habit.kind == .quit {
            expected = false
        } else if case .weekly(let times) = habit.schedule {
            expected = assumeUndone ? true : habit.completionsThisWeek(now: day, calendar: calendar) < times
        } else {
            expected = habit.schedule.isScheduled(on: day, calendar: calendar)
        }
        let pending: Bool
        if assumeUndone {
            pending = expected
        } else {
            pending = expected && !HabitActions.isDone(habit, on: day) && !HabitActions.isSkipped(habit, on: day)
        }
        // Yarın için: bugün yapılmadıysa seri zaten bozulmuş olur.
        let streak = habit.schedule.isWeekly ? 0 : (assumeUndone && !doneToday ? 0 : habit.currentStreak)
        return Item(name: habit.name, isPending: pending, streak: streak)
    }

    /// Bugünün ve yarının bildirimini veritabanındaki duruma göre yeniden kurar.
    /// Yarınki, uygulama yarın hiç açılmasa da gelsin diye şimdiden kurulur.
    static func refresh(habits: [Habit], now: Date = Date(), calendar: Calendar = .current) async {
        let center = UNUserNotificationCenter.current()
        let stale = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(identifierPrefix) }
        center.removePendingNotificationRequests(withIdentifiers: stale)
        guard isEnabled, !habits.isEmpty else { return }
        guard await center.notificationSettings().authorizationStatus == .authorized else { return }

        let today = calendar.startOfDay(for: now)
        let minute = Self.minute
        for offset in 0...1 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: today),
                  let fireDate = calendar.date(byAdding: .minute, value: minute, to: day),
                  fireDate > now else { continue }
            let items = habits.map { item(for: $0, on: day, assumeUndone: offset == 1, calendar: calendar) }
            guard let text = content(for: items) else { continue }
            let content = UNMutableNotificationContent()
            content.title = text.title
            content.body = text.body
            content.sound = .default
            let components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            try? await center.add(UNNotificationRequest(identifier: identifier(for: day, calendar: calendar), content: content, trigger: trigger))
        }
    }
}
