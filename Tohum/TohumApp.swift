import SwiftUI
import SwiftData

@main
struct TohumApp: App {
    init() {
        LegacyStoreMigration.runIfNeeded()
    }

    var body: some Scene {
        WindowGroup {
            TodayView()
        }
        // Veriler telefonda, widget ile ortak klasörde durur (bkz. Shared/SharedStore.swift).
        // iCloud senkronu ayrı bir adımda açılacak; modeller buna hazır yazıldı.
        .modelContainer(SharedStore.container)
    }
}
