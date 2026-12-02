import Foundation
import SwiftData

/// Uygulama ve widget aynı veritabanını kullanır. Bunun için veritabanı,
/// ikisinin de erişebildiği ortak klasörde (App Group) durur.
enum SharedStore {
    static let appGroupID = "group.com.efegunay.tohum"
    /// Kullanıcının kendi iCloud hesabındaki özel alan. Bizim sunucumuz yok.
    static let cloudContainerID = "iCloud.com.efegunay.tohum"

    static let schema = Schema([Habit.self, HabitLog.self, JournalEntry.self, FocusSession.self, JournalAttachment.self])

    /// Veritabanının nasıl açılacağı.
    enum Mode: Equatable {
        /// Diske yazmayan boş veritabanı (ekran testleri).
        case memory
        /// Yalnızca telefonda duran veritabanı.
        case local
        /// Telefonda durur, ayrıca kullanıcının iCloud hesabıyla eşitlenir.
        case cloud
    }

    /// Hangi durumda hangi veritabanı açılır:
    /// - Ekran testleri: boş ve geçici, kullanıcının verisine dokunmaz.
    /// - Birim testleri: yerel, iCloud'a hiçbir şey göndermez.
    /// - Widget: aynı dosyayı yerel olarak açar. Eşitlemeyi yalnızca uygulama yapar;
    ///   kısa ömürlü widget süreci iCloud ile konuşmaz.
    /// - Uygulama: iCloud ile eşitlenir.
    static func mode(arguments: [String], environment: [String: String], isExtension: Bool) -> Mode {
        if arguments.contains("-uiTesting") { return .memory }
        if environment["XCTestConfigurationFilePath"] != nil { return .local }
        if isExtension { return .local }
        return .cloud
    }

    static var currentMode: Mode {
        mode(
            arguments: ProcessInfo.processInfo.arguments,
            environment: ProcessInfo.processInfo.environment,
            isExtension: Bundle.main.bundlePath.hasSuffix(".appex")
        )
    }

    /// Veritabanı dosyasının ortak klasördeki yeri.
    static var storeURL: URL {
        let base = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID)
            ?? URL.applicationSupportDirectory
        let folder = base.appending(path: "Library/Application Support", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appending(path: "Tohum.store")
    }

    /// iCloud eşitlemesi bu çalıştırmada açık mı?
    private(set) static var isCloudEnabled = false

    /// Depo dosyası açılamadı; uygulama geçici, boş bir veritabanıyla açıldı.
    /// Her açılışta çökmek yerine kullanıcıya ne olduğunu anlatan bir ekran gösterilir.
    private(set) static var didFailToOpen = false

    static let container: ModelContainer = {
        switch currentMode {
        case .memory:
            if let memory = try? inMemoryContainer() { return memory }
        case .cloud:
            // iCloud açılamazsa (ör. imzalama eksikse) uygulama çökmesin,
            // veriler telefonda kalmaya devam etsin.
            if let cloud = try? diskContainer(cloudKitDatabase: .private(cloudContainerID)) {
                isCloudEnabled = true
                return cloud
            }
        case .local:
            break
        }
        // Güncellemeden sonraki ilk açılışta uygulama ve widget aynı anda şema geçişi
        // yapmaya kalkarsa biri "depo sürümü uyuşmuyor" hatası alabilir. Öteki süreç geçişi
        // bitirince depo açılır; bu yüzden hemen çökmek yerine kısa aralıklarla yeniden denenir.
        // Depo dosyasına burada dokunulmaz: silinmez, taşınmaz, üzerine yazılmaz.
        var lastError: Error?
        for attempt in 0..<openAttempts {
            if attempt > 0 { Thread.sleep(forTimeInterval: retryDelay) }
            do {
                return try diskContainer(cloudKitDatabase: .none)
            } catch {
                lastError = error
            }
        }
        // Depo dosyasına yine dokunulmaz; bir sonraki açılışta yeniden denenir.
        _ = lastError
        didFailToOpen = true
        if let memory = try? inMemoryContainer() { return memory }
        fatalError("Veritabanı açılamadı: \(String(describing: lastError))")
    }()

    /// Depo açılamazsa toplam kaç kez denenir ve denemeler arasında ne kadar beklenir.
    private static let openAttempts = 4
    private static let retryDelay: TimeInterval = 0.5

    private static func diskContainer(cloudKitDatabase: ModelConfiguration.CloudKitDatabase) throws -> ModelContainer {
        let configuration = ModelConfiguration(schema: schema, url: storeURL, cloudKitDatabase: cloudKitDatabase)
        return try ModelContainer(for: schema, configurations: [configuration])
    }

    /// Testler ve önizlemeler için, diske yazmayan boş veritabanı.
    static func inMemoryContainer() throws -> ModelContainer {
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        return try ModelContainer(for: schema, configurations: [configuration])
    }
}
