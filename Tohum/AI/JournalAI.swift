import Foundation

/// Yorum istenirken modele verilen bilgiler.
struct JournalAIInput: Equatable {
    var text: String
    var moodLabel: String?
    var question: String
    /// Bugün tamamlanan ve bekleyen alışkanlıkların adları.
    var doneHabits: [String] = []
    var pendingHabits: [String] = []
}

enum JournalAIError: LocalizedError, Equatable {
    case off
    case missingKey
    case onDeviceUnavailable(String)
    case invalidKey
    case rateLimited
    case refused
    case emptyResponse
    case server(Int, String)
    case network(String)

    var errorDescription: String? {
        switch self {
        case .off:
            String(localized: "AI kapalı. Ayarlardan bir seçenek belirle.")
        case .missingKey:
            String(localized: "API anahtarı girilmemiş. AI ayarlarından anahtarını ekle.")
        case .onDeviceUnavailable(let reason):
            reason
        case .invalidKey:
            String(localized: "API anahtarı kabul edilmedi. Anahtarı kontrol et.")
        case .rateLimited:
            String(localized: "Çok fazla istek gönderildi ya da kotan doldu. Biraz sonra yeniden dene.")
        case .refused:
            String(localized: "Model bu yazıya yorum yapmadı.")
        case .emptyResponse:
            String(localized: "Modelden boş yanıt geldi. Yeniden dene.")
        case .server(let code, let message):
            String(localized: "Sunucu hatası (\(code)): \(message)")
        case .network(let message):
            String(localized: "Bağlantı kurulamadı: \(message)")
        }
    }
}

/// Günlük yorumu yazabilen her şey: cihaz üstü model, bulut sağlayıcı ya da test sahtesi.
protocol JournalCommenter {
    /// Verilen yönergeyle tek bir iletiye yanıt üretir.
    func respond(instructions: String, message: String) async throws -> String
}

extension JournalCommenter {
    /// Bir günlük yazısına kısa yorum.
    func comment(on input: JournalAIInput) async throws -> String {
        try await respond(instructions: JournalAIPrompt.instructions, message: JournalAIPrompt.userMessage(for: input))
    }
}

enum JournalAIPrompt {
    /// Modelin rolü. Kısa ve yargısız bir yansıtma istenir; teşhis ya da uzun öğüt değil.
    static let instructions = """
    Bir alışkanlık ve günlük uygulamasında, kullanıcının bugünkü günlük yazısına kısa bir yorum yazıyorsun. \
    Kullanıcı yazıyı az önce yazdı ve yorumu hemen altında okuyacak; yorum bir arkadaşın düşünceli notu gibi olmalı.

    Yazıda gerçekten geçen bir ayrıntıya değin ki kullanıcı okunduğunu hissetsin. Sıcak ama dürüst ol: \
    abartılı övgü ve genel geçer motivasyon cümleleri yazma. Uygunsa yarın için tek bir küçük, somut adım öner; \
    yazı yalnızca paylaşmak içinse öneri verme. Tıbbi ya da psikolojik teşhis koyma. Kullanıcı kendine zarar \
    vermekten ya da ağır bir bunalımdan söz ediyorsa bunu ciddiye al ve güvendiği birine ya da bir uzmana \
    ulaşmasını nazikçe öner.

    Biçim: en fazla dört cümle, düz metin, başlık ya da madde işareti yok. Kullanıcının yazdığı dilde yanıt ver.
    """

    static func userMessage(for input: JournalAIInput) -> String {
        var lines: [String] = []
        if let mood = input.moodLabel, !mood.isEmpty {
            lines.append("Ruh hali: \(mood)")
        }
        if !input.question.isEmpty {
            lines.append("Günün sorusu: \(input.question)")
        }
        if !input.doneHabits.isEmpty {
            lines.append("Bugün tamamlanan alışkanlıklar: \(input.doneHabits.joined(separator: ", "))")
        }
        if !input.pendingHabits.isEmpty {
            lines.append("Bugün henüz işaretlenmeyen alışkanlıklar: \(input.pendingHabits.joined(separator: ", "))")
        }
        lines.append("")
        lines.append("Günlük yazısı:")
        lines.append(input.text.isEmpty ? "(Kullanıcı yazı yazmadı, yalnızca ruh halini işaretledi.)" : input.text)
        return lines.joined(separator: "\n")
    }
}

/// Seçili ayara göre doğru yorumcuyu verir.
enum JournalAI {
    static let uiTestStubArgument = "-uiTestingAI"

    static var isEnabled: Bool {
        // AI bir modüldür: modül kapalıyken seçili sağlayıcı olsa da kullanılmaz.
        isStubbed || (ModuleState.shared.isOn(.ai) && AISettings.provider() != .off)
    }

    static var isStubbed: Bool {
        ProcessInfo.processInfo.arguments.contains(uiTestStubArgument)
    }

    static func commenter(
        provider: AIProviderKind = AISettings.provider(),
        keychain: KeychainStore = KeychainStore()
    ) throws -> JournalCommenter {
        if isStubbed { return StubCommenter() }
        switch provider {
        case .off:
            throw JournalAIError.off
        case .onDevice:
            return OnDeviceCommenter()
        case .anthropic, .openAI, .google:
            guard let key = keychain.read(account: provider.rawValue), !key.isEmpty else {
                throw JournalAIError.missingKey
            }
            let model = AISettings.model(for: provider)
            switch provider {
            case .openAI: return OpenAICommenter(apiKey: key, model: model)
            case .google: return GeminiCommenter(apiKey: key, model: model)
            default: return AnthropicCommenter(apiKey: key, model: model)
            }
        }
    }
}

/// Ekran testleri için: ağa çıkmadan sabit bir yorum döner.
struct StubCommenter: JournalCommenter {
    func respond(instructions: String, message: String) async throws -> String {
        if instructions == HabitSuggestionPrompt.instructions {
            return "1. Esneme yap\n- Kitap oku\nErken kalk\n"
        }
        if instructions == WeeklySummaryPrompt.instructions {
            return "Test özeti: \(message.components(separatedBy: "\n").first ?? "")"
        }
        let text = message.components(separatedBy: "Günlük yazısı:\n").last ?? ""
        return "Test yorumu: \(text.prefix(20))"
    }
}
