import Foundation

/// Widget'lardan önceki sürümlerde veritabanı uygulamanın kendi klasöründeydi.
/// İlk açılışta onu widget ile ortak klasöre kopyalar; böylece eski veriler kaybolmaz.
enum LegacyStoreMigration {
    static func runIfNeeded() {
        let files = FileManager.default
        let old = URL.applicationSupportDirectory.appending(path: "default.store")
        let new = SharedStore.storeURL
        guard old != new, files.fileExists(atPath: old.path), !files.fileExists(atPath: new.path) else { return }
        // SQLite veritabanı üç dosyadan oluşur; üçü birlikte taşınmalı.
        for suffix in ["", "-wal", "-shm"] {
            let source = URL(fileURLWithPath: old.path + suffix)
            let target = URL(fileURLWithPath: new.path + suffix)
            if files.fileExists(atPath: source.path) {
                try? files.copyItem(at: source, to: target)
            }
        }
    }
}
