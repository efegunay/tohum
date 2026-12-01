import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Apple'ın cihaz üstü modeli. Anahtar gerekmez ve yazı telefondan çıkmaz.
/// iOS 26 ve Apple Intelligence destekleyen bir cihaz gerekir.
struct OnDeviceCommenter: JournalCommenter {
    /// Kullanılabiliyorsa nil, kullanılamıyorsa kullanıcıya gösterilecek neden.
    static var unavailableReason: String? {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            switch SystemLanguageModel.default.availability {
            case .available:
                // Model hazır olsa bile telefonun dilini desteklemiyor olabilir.
                if !SystemLanguageModel.default.supportsLocale() {
                    return String(localized: "Cihaz üstü model telefonunun dilini henüz desteklemiyor.")
                }
                return nil
            case .unavailable(.deviceNotEligible):
                return String(localized: "Bu cihaz Apple Intelligence'ı desteklemiyor.")
            case .unavailable(.appleIntelligenceNotEnabled):
                return String(localized: "Apple Intelligence kapalı. Ayarlar'dan açabilirsin.")
            case .unavailable(.modelNotReady):
                return String(localized: "Cihaz üstü model henüz hazır değil (indiriliyor olabilir). Biraz sonra yeniden dene.")
            case .unavailable:
                return String(localized: "Cihaz üstü model şu an kullanılamıyor.")
            }
        }
        #endif
        return String(localized: "Cihaz üstü AI için iOS 26 ya da üstü gerekir.")
    }

    func comment(on input: JournalAIInput) async throws -> String {
        if let reason = Self.unavailableReason {
            throw JournalAIError.onDeviceUnavailable(reason)
        }
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            let session = LanguageModelSession(instructions: JournalAIPrompt.instructions)
            do {
                let response = try await session.respond(to: JournalAIPrompt.userMessage(for: input))
                let text = response.content.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !text.isEmpty else { throw JournalAIError.emptyResponse }
                return text
            } catch let error as JournalAIError {
                throw error
            } catch {
                // Sistemin ham hata metni kullanıcıya bir şey anlatmıyor; anlaşılır bir cümle gösterilir.
                throw JournalAIError.onDeviceUnavailable(
                    String(localized: "Cihaz üstü model yorum üretemedi. Biraz sonra yeniden dene ya da AI ayarlarından başka bir seçenek belirle.")
                )
            }
        }
        #endif
        throw JournalAIError.onDeviceUnavailable(String(localized: "Cihaz üstü AI için iOS 26 ya da üstü gerekir."))
    }
}
