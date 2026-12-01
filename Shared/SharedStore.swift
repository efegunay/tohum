import Foundation
import SwiftData

/// Uygulama ve widget aynı veritabanını kullanır. Bunun için veritabanı,
/// ikisinin de erişebildiği ortak klasörde (App Group) durur.
enum SharedStore {
    static let appGroupID = "group.com.efegunay.tohum"

    static let schema = Schema([Habit.self, HabitLog.self, JournalEntry.self])

    /// Veritabanı dosyasının ortak klasördeki yeri.
    static var storeURL: URL {
        let base = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID)
            ?? URL.applicationSupportDirectory
        let folder = base.appending(path: "Library/Application Support", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appending(path: "Tohum.store")
    }

    static let container: ModelContainer = {
        // Ekran testleri her seferinde boş ve geçici bir veritabanıyla başlar;
        // böylece testler kullanıcının gerçek verisine dokunmaz.
        if ProcessInfo.processInfo.arguments.contains("-uiTesting"),
           let memory = try? inMemoryContainer() {
            return memory
        }
        let configuration = ModelConfiguration(
            schema: schema,
            url: storeURL,
            cloudKitDatabase: .none   // iCloud senkronu ayrı bir adımda açılacak
        )
        do {
            return try ModelContainer(for: schema, configurations: [configuration])
        } catch {
            fatalError("Veritabanı açılamadı: \(error)")
        }
    }()

    /// Testler ve önizlemeler için, diske yazmayan boş veritabanı.
    static func inMemoryContainer() throws -> ModelContainer {
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        return try ModelContainer(for: schema, configurations: [configuration])
    }
}
