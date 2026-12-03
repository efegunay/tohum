import SwiftUI
import SwiftData

@main
struct TohumApp: App {
    @UIApplicationDelegateAdaptor(TohumAppDelegate.self) private var appDelegate

    init() {
        LegacyStoreMigration.runIfNeeded()
        _ = SharedStore.container
        Self.migrateModules()
        NotificationActions.shared.register()
        QuickLog.installWidgetBridge()
        #if DEBUG
        DemoData.loadIfRequested(into: SharedStore.container.mainContext)
        #endif
        Task { @MainActor in
            WaterHabitMigration.run(in: SharedStore.container.mainContext)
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

    /// Güncellemeyle gelen kullanıcıda var olan özellikler açık kalsın (bkz. `AppModules`).
    private static func migrateModules() {
        guard SharedStore.currentMode != .memory else { return }
        let context = ModelContext(SharedStore.container)
        let habits = (try? context.fetchCount(FetchDescriptor<Habit>())) ?? 0
        let entries = (try? context.fetchCount(FetchDescriptor<JournalEntry>())) ?? 0
        AppModules.migrateIfNeeded(isExistingUser: habits + entries > 0, aiWasConfigured: AISettings.provider() != .off)
        ModuleState.shared.reload()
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
