import CoreData
import Foundation
import SwiftData
import WidgetKit

/// iCloud'dan başka bir cihazın değişiklikleri geldiğinde widget'ları ve
/// hatırlatıcıları günceller. Listeler kendiliğinden yenilenir; widget ve
/// bildirimler ise cihaza özel olduğu için elle güncellenmeleri gerekir.
@MainActor
final class CloudSyncMonitor {
    static let shared = CloudSyncMonitor()

    private var observer: NSObjectProtocol?
    private var pending: Task<Void, Never>?

    func start() {
        guard SharedStore.isCloudEnabled, observer == nil else { return }
        observer = NotificationCenter.default.addObserver(
            forName: .NSPersistentStoreRemoteChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.scheduleRefresh() }
        }
        scheduleRefresh()
    }

    /// Değişiklikler art arda gelir; hepsi bitince tek bir kez güncellemek yeterli.
    private func scheduleRefresh() {
        pending?.cancel()
        pending = Task {
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            let habits = (try? SharedStore.container.mainContext.fetch(FetchDescriptor<Habit>())) ?? []
            await ReminderScheduler.syncAll(habits)
            HealthBackground.shared.refresh()
            WidgetCenter.shared.reloadAllTimelines()
        }
    }
}
