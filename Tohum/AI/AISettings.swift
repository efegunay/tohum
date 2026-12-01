import Foundation

/// Günlük yorumunu kimin yazacağı.
enum AIProviderKind: String, CaseIterable, Identifiable {
    /// AI kapalı: hiçbir yazı hiçbir yere gönderilmez.
    case off
    /// Apple'ın cihaz üstü modeli. Anahtar gerekmez, yazı telefondan çıkmaz.
    case onDevice
    /// Kullanıcının kendi API anahtarıyla bulut sağlayıcıları.
    case anthropic
    case openAI
    case google

    var id: String { rawValue }

    var title: String {
        switch self {
        case .off: String(localized: "Kapalı")
        case .onDevice: String(localized: "Cihaz üstü (Apple)")
        case .anthropic: String(localized: "Claude (kendi anahtarın)")
        case .openAI: String(localized: "ChatGPT (kendi anahtarın)")
        case .google: String(localized: "Gemini (kendi anahtarın)")
        }
    }

    /// Yazıyı cihazın dışına gönderir mi?
    var sendsDataOffDevice: Bool { company != nil }

    /// Yazının gönderildiği şirket; cihaz dışına çıkmayan seçeneklerde nil.
    var company: String? {
        switch self {
        case .off, .onDevice: nil
        case .anthropic: "Anthropic"
        case .openAI: "OpenAI"
        case .google: "Google"
        }
    }

    /// Kullanıcı model adı yazmadıysa kullanılan model.
    var defaultModel: String {
        switch self {
        case .off, .onDevice: ""
        case .anthropic: "claude-opus-5-5"
        case .openAI: "gpt-6.2-sol"
        case .google: "gemini-3.8-flash"
        }
    }

    /// Sağlayıcının API anahtarı oluşturma sayfası; cihaz dışına çıkmayan seçeneklerde nil.
    var keyPageURL: URL? {
        switch self {
        case .off, .onDevice: nil
        case .anthropic: URL(string: "https://platform.claude.com/settings/keys")
        case .openAI: URL(string: "https://platform.openai.com/api-keys")
        case .google: URL(string: "https://aistudio.google.com/apikey")
        }
    }

    var modelKey: String { "ai.\(rawValue).model" }
}

/// AI ile ilgili tercihler. Anahtarlar burada değil, Anahtar Zinciri'nde durur.
enum AISettings {
    static let providerKey = "ai.provider"
    static let defaultAnthropicModel = AIProviderKind.anthropic.defaultModel

    static func provider(defaults: UserDefaults = .standard) -> AIProviderKind {
        AIProviderKind(rawValue: defaults.string(forKey: providerKey) ?? "") ?? .off
    }

    static func model(for provider: AIProviderKind, defaults: UserDefaults = .standard) -> String {
        let stored = (defaults.string(forKey: provider.modelKey) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return stored.isEmpty ? provider.defaultModel : stored
    }
}
