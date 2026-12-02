import Foundation
import LocalAuthentication
import Observation

/// Günlük kilidi: açıksa Günlük sekmesi Face ID, Touch ID ya da telefon parolasıyla açılır.
/// Uygulama arka plana geçince yeniden kilitlenir. Ayar iCloud anahtar-değer deposuyla
/// aynı hesaptaki cihazlara da geçer: bir cihazda kilitlenen günlük diğerlerinde açık kalmaz.
@MainActor
@Observable
final class JournalLock {
    static let shared = JournalLock()
    static let defaultsKey = "journalLock"

    private(set) var isEnabled: Bool
    private(set) var isUnlocked = false
    /// Aynı anda birden çok kilit örtüsü görünür (liste + açık sayfa); tek kimlik sorulsun.
    private var isAuthenticating = false

    /// Günlük şu anda gizli mi?
    var isLocked: Bool { isEnabled && !isUnlocked }

    /// Kilit ekranı açılır açılmaz kimlik sorulsun mu?
    static var autoPrompts: Bool { !isStubbed }

    /// Ekran ve birim testlerinde gerçek kimlik doğrulama yapılmaz; hep başarılı sayılır.
    private static var isStubbed: Bool {
        ProcessInfo.processInfo.arguments.contains("-uiTesting")
            || ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }

    /// Testlerde iCloud'a yazılmaz.
    private static var cloud: NSUbiquitousKeyValueStore? { isStubbed ? nil : .default }

    init() {
        // Testlerde ayar diske yazılmaz; her açılış kilitsiz başlar.
        isEnabled = Self.isStubbed ? false : UserDefaults.standard.bool(forKey: Self.defaultsKey)
        guard let cloud = Self.cloud else { return }
        NotificationCenter.default.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification, object: cloud, queue: .main
        ) { _ in
            Task { @MainActor in JournalLock.shared.applyCloudValue() }
        }
        cloud.synchronize()
        if cloud.object(forKey: Self.defaultsKey) == nil {
            // İlk kez: bu cihazdaki ayar buluta taşınır.
            if isEnabled { cloud.set(true, forKey: Self.defaultsKey) }
        } else {
            applyCloudValue()
        }
    }

    /// Başka bir cihazda kilit açıldı ya da kapatıldı.
    func applyCloudValue() {
        guard let remote = Self.cloud?.object(forKey: Self.defaultsKey) as? Bool, remote != isEnabled else { return }
        // Parolası olmayan cihazda kilit kurulamaz; kurulsa günlük bir daha açılamazdı.
        if remote, !Self.canAuthenticate { return }
        isEnabled = remote
        if remote { isUnlocked = false }
        UserDefaults.standard.set(remote, forKey: Self.defaultsKey)
    }

    func lock() {
        isUnlocked = false
    }

    /// Kimlik doğrular ve günlüğü açar.
    @discardableResult
    func unlock() async -> Bool {
        guard isLocked else { return true }
        guard !isAuthenticating else { return false }
        isAuthenticating = true
        defer { isAuthenticating = false }
        let ok = await Self.authenticate(reason: String(localized: "Günlüğünü açmak için"))
        if ok { isUnlocked = true }
        return ok
    }

    enum ChangeResult: Equatable {
        case changed
        /// Kimlik doğrulanamadı ya da kullanıcı vazgeçti.
        case cancelled
        /// Telefonda parola yok; kilit kurulamaz.
        case unavailable
    }

    /// Kilidi açıp kapatmak da kimlik doğrulaması ister.
    func setEnabled(_ on: Bool) async -> ChangeResult {
        guard on != isEnabled else { return .changed }
        guard Self.canAuthenticate else { return .unavailable }
        let reason = on ? String(localized: "Günlük kilidini açmak için") : String(localized: "Günlük kilidini kapatmak için")
        guard await Self.authenticate(reason: reason) else { return .cancelled }
        isEnabled = on
        isUnlocked = true
        if !Self.isStubbed { UserDefaults.standard.set(on, forKey: Self.defaultsKey) }
        Self.cloud?.set(on, forKey: Self.defaultsKey)
        return .changed
    }

    static var canAuthenticate: Bool {
        if isStubbed { return true }
        return LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil)
    }

    /// Face ID ya da Touch ID; olmazsa telefon parolası.
    static func authenticate(reason: String) async -> Bool {
        if isStubbed { return true }
        let context = LAContext()
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else { return false }
        return (try? await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)) ?? false
    }
}
