import Foundation
import Observation

/// Ayarlardan açılan ek özellikler. Yeni kullanıcıda hepsi kapalı gelir; ilk açılış sade olur.
/// Güncellemeyle gelen kullanıcıda daha önce var olan özellikler açık kalır (bkz. `migrateIfNeeded`).
/// Ayar ortak klasörde durur; widget ve Siri komutları da aynı değeri görür.
enum AppModule: String, CaseIterable, Identifiable {
    case focus
    case ai
    case shared
    case voice
    case siri
    case focusFilter

    var id: String { rawValue }

    var key: String { "module.\(rawValue)" }

    var title: String {
        switch self {
        case .focus: String(localized: "Odak sayacı")
        case .ai: String(localized: "AI günlük")
        case .shared: String(localized: "Ortak alışkanlıklar")
        case .voice: String(localized: "Sesli not ve dikte")
        case .siri: String(localized: "Siri ve Kısayollar")
        case .focusFilter: String(localized: "Odak filtresi")
        }
    }

    var detail: String {
        switch self {
        case .focus: String(localized: "Bir alışkanlığa odaklanmak için zamanlayıcı; kilit ekranında geri sayım.")
        case .ai: String(localized: "Günlüğüne yorum, haftalık özet ve alışkanlık önerileri. Kendi anahtarınla ya da telefondaki modelle çalışır.")
        case .shared: String(localized: "Bir alışkanlığı başka biriyle birlikte takip et.")
        case .voice: String(localized: "Günlüğe sesli not ekle ya da konuşarak yaz.")
        case .siri: String(localized: "\"Tohum'da su içmeyi tamamla\" ya da \"Tohum bugün ne kaldı\" gibi komutlar.")
        case .focusFilter: String(localized: "iPhone'daki bir Odak modu açıkken yalnızca seçtiğin alışkanlıklar görünür.")
        }
    }

    var symbol: String {
        switch self {
        case .focus: "timer"
        case .ai: "sparkles"
        case .shared: "person.2"
        case .voice: "mic"
        case .siri: "waveform"
        case .focusFilter: "moon"
        }
    }
}

enum AppModules {
    static let migratedKey = "modulesMigrated"
    /// Ekran testleri bütün modüller açıkken çalışır; bu argümanla varsayılan (kapalı) hâl denenir.
    static let uiTestDefaultsArgument = "-uiTestingModulesDefault"

    static var defaults: UserDefaults {
        UserDefaults(suiteName: SharedStore.appGroupID) ?? .standard
    }

    private static var allOnForUITests: Bool {
        let arguments = ProcessInfo.processInfo.arguments
        return arguments.contains("-uiTesting") && !arguments.contains(uiTestDefaultsArgument)
    }

    /// Ekran testlerinde ayar diske yazılmaz.
    nonisolated(unsafe) private static var memory: [AppModule: Bool] = [:]

    static func isOn(_ module: AppModule, in defaults: UserDefaults = AppModules.defaults) -> Bool {
        if SharedStore.currentMode == .memory {
            return memory[module] ?? allOnForUITests
        }
        return defaults.bool(forKey: module.key)
    }

    static func set(_ module: AppModule, _ on: Bool, in defaults: UserDefaults = AppModules.defaults) {
        if SharedStore.currentMode == .memory {
            memory[module] = on
        } else {
            defaults.set(on, forKey: module.key)
        }
        ModuleState.shared.reload()
    }

    /// Bu sürümden önce Tohum'u kullanan biri özelliklerini kaybetmesin: verisi olan kullanıcıda
    /// modüller açık başlar. AI yalnızca daha önce bir sağlayıcı seçildiyse açılır.
    /// Yeni kullanıcıda hepsi kapalı kalır. Bir kez çalışır.
    @discardableResult
    static func migrateIfNeeded(isExistingUser: Bool, aiWasConfigured: Bool, in defaults: UserDefaults = AppModules.defaults) -> Bool {
        guard !defaults.bool(forKey: migratedKey) else { return false }
        defaults.set(true, forKey: migratedKey)
        guard isExistingUser else { return false }
        for module in AppModule.allCases where module != .ai {
            defaults.set(true, forKey: module.key)
        }
        defaults.set(aiWasConfigured, forKey: AppModule.ai.key)
        return true
    }
}

/// Ekranlar modüllerin açık olup olmadığını buradan okur; biri değişince yeniden çizilir.
@Observable
final class ModuleState {
    nonisolated(unsafe) static let shared = ModuleState()
    private(set) var values: [AppModule: Bool] = [:]

    init() { reload() }

    func reload() {
        values = Dictionary(uniqueKeysWithValues: AppModule.allCases.map { ($0, AppModules.isOn($0)) })
    }

    func isOn(_ module: AppModule) -> Bool { values[module] ?? false }
}
