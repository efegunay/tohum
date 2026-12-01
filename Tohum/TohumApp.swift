import SwiftUI
import SwiftData

@main
struct TohumApp: App {
    init() {
        LegacyStoreMigration.runIfNeeded()
        _ = SharedStore.container
        Task { @MainActor in CloudSyncMonitor.shared.start() }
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
