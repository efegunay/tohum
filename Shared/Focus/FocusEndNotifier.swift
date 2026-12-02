import Foundation
import UserNotifications

/// Geri sayım dolduğunda gelen bildirim. Uygulama arka plandayken ya da telefon
/// kilitliyken sayaç sistemde sürse de uygulama uyuduğu için kendisi haber veremez;
/// bu yüzden bitiş anı için önceden yerel bildirim kurulur. Kilit ekranındaki durum her
/// değiştiğinde (başlat, duraklat, mola, devam, bitir) bildirim yeniden kurulur ya da silinir.
enum FocusEndNotifier {
    static let identifier = "focusEnd"

    /// Bu durumda bildirimin geleceği an: yalnızca çalışan geri sayımda.
    static func fireDate(for state: FocusActivityAttributes.ContentState?, now: Date = Date()) -> Date? {
        guard let state, state.pausedAt == nil, state.countsDown, !state.isOverrun,
              state.phase == .running, state.timerEnd > now.addingTimeInterval(1) else { return nil }
        return state.timerEnd
    }

    static func sync(_ state: FocusActivityAttributes.ContentState?, habitName: String?) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        center.removeDeliveredNotifications(withIdentifiers: [identifier])
        guard let date = fireDate(for: state) else { return }
        let content = UNMutableNotificationContent()
        content.title = String(localized: "Süre doldu")
        if let habitName, !habitName.isEmpty {
            content.body = String(localized: "\(habitName) için odak süren bitti. Devam etmek ya da bitirmek için dokun.")
        } else {
            content.body = String(localized: "Odak süren bitti. Devam etmek ya da bitirmek için dokun.")
        }
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, date.timeIntervalSinceNow), repeats: false)
        center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: trigger))
    }

    static func cancel() {
        sync(nil, habitName: nil)
    }
}
