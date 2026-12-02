import SwiftUI
import SwiftData

@main
struct TohumApp: App {
    @UIApplicationDelegateAdaptor(TohumAppDelegate.self) private var appDelegate

    init() {
        LegacyStoreMigration.runIfNeeded()
        _ = SharedStore.container
        NotificationActions.shared.register()
        QuickLog.installWidgetBridge()
        #if DEBUG
        DemoData.loadIfRequested(into: SharedStore.container.mainContext)
        #endif
        Task { @MainActor in
            CloudSyncMonitor.shared.start()
            // Uygulama Sağlık verisi için arka planda uyandırıldığında da buradan geçer.
            HealthBackground.shared.refresh()
            // Önceki sürümde kurulan hatırlatıcılarda bildirim düğmeleri yok. iCloud açıkken
            // hatırlatıcılar zaten her açılışta yeniden kurulur; kapalıyken bir kez yenilenir.
            let migratedKey = "reminderActionsAdded"
            if !SharedStore.isCloudEnabled, !UserDefaults.standard.bool(forKey: migratedKey) {
                UserDefaults.standard.set(true, forKey: migratedKey)
                let habits = (try? SharedStore.container.mainContext.fetch(FetchDescriptor<Habit>())) ?? []
                await ReminderScheduler.syncAll(habits)
            }
            await WorkoutRecorder.recoverLiveSession()
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
        }
        // Veriler telefonda, widget ile ortak klasörde durur ve kullanıcının kendi
        // iCloud hesabıyla eşitlenir (bkz. Shared/SharedStore.swift).
        .modelContainer(SharedStore.container)
    }
}
