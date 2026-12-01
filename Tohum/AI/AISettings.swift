import Foundation

/// Günlük yorumunu kimin yazacağı.
enum AIProviderKind: String, CaseIterable, Identifiable {
    /// AI kapalı: hiçbir yazı hiçbir yere gönderilmez.
    case off
    /// Apple'ın cihaz üstü modeli. Anahtar gerekmez, yazı telefondan çıkmaz.
    case onDevice
    /// Kullanıcının kendi Anthropic API anahtarı.
    case anthropic

    var id: String { rawValue }

    var title: String {
        switch self {
        case .off: String(localized: "Kapalı")
        case .onDevice: String(localized: "Cihaz üstü (Apple)")
        case .anthropic: String(localized: "Claude (kendi anahtarın)")
        }
    }

    /// Yazıyı cihazın dışına gönderir mi?
    var sendsDataOffDevice: Bool { self == .anthropic }
}

/// AI ile ilgili tercihler. Anahtarlar burada değil, Anahtar Zinciri'nde durur.
enum AISettings {
    static let providerKey = "ai.provider"
    static let anthropicModelKey = "ai.anthropic.model"
    static let defaultAnthropicModel = "claude-opus-5-5"

    static func provider(defaults: UserDefaults = .standard) -> AIProviderKind {
        AIProviderKind(rawValue: defaults.string(forKey: providerKey) ?? "") ?? .off
    }

    static func anthropicModel(defaults: UserDefaults = .standard) -> String {
        let stored = (defaults.string(forKey: anthropicModelKey) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return stored.isEmpty ? defaultAnthropicModel : stored
    }
}
