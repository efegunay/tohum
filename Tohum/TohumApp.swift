import SwiftUI
import SwiftData

@main
struct TohumApp: App {
    init() {
        LegacyStoreMigration.runIfNeeded()
        _ = SharedStore.container
        Task { @MainActor in
            CloudSyncMonitor.shared.start()
            // Uygulama Sağlık verisi için arka planda uyandırıldığında da buradan geçer.
            HealthBackground.shared.refresh()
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
