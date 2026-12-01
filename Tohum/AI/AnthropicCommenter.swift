import Foundation

/// Ağ isteğini gönderen şey. Testlerde sahtesiyle değiştirilir.
typealias AIHTTPTransport = (URLRequest) async throws -> (Data, HTTPURLResponse)

/// Kullanıcının kendi Anthropic API anahtarıyla, telefondan doğrudan Anthropic'e
/// istek gönderir. Arada bizim bir sunucumuz yok.
struct AnthropicCommenter: JournalCommenter {
    static let endpoint = URL(string: "https://api.anthropic.com/v1/messages")!
    static let apiVersion = "2026-10-21"
    static let fallbackBeta = "server-side-fallback-2026-07-01"

    var apiKey: String
    var model: String
    var transport: AIHTTPTransport = AnthropicCommenter.urlSessionTransport

    static func urlSessionTransport(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }
        return (data, http)
    }

    func makeRequest(for input: JournalAIInput) throws -> URLRequest {
        var body: [String: Any] = [
            "model": model,
            // Düşünme payı da bu sınıra dahil; kısa bir yorum için fazlasıyla yeterli.
            "max_tokens": 4000,
            "system": JournalAIPrompt.instructions,
            "messages": [
                ["role": "user", "content": JournalAIPrompt.userMessage(for: input)]
            ],
            // Kısa bir yorum için düşük çaba yeterli: daha hızlı ve kullanıcıya daha ucuz.
            "output_config": ["effort": "low"],
        ]
        var request = URLRequest(url: Self.endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 60
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue(Self.apiVersion, forHTTPHeaderField: "anthropic-version")
        // Varsayılan modelde, güvenlik sınıflandırıcısı isteği reddederse Anthropic'in
        // önerdiği yedek modele sunucu tarafında geçilir. Kullanıcı başka bir model
        // yazdıysa bu parametre o modelde desteklenmeyebilir, o yüzden eklenmez.
        if model == AISettings.defaultAnthropicModel {
            body["fallbacks"] = "default"
            request.setValue(Self.fallbackBeta, forHTTPHeaderField: "anthropic-beta")
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body, options: [.sortedKeys])
        return request
    }

    func comment(on input: JournalAIInput) async throws -> String {
        let request = try makeRequest(for: input)
        let data: Data
        let response: HTTPURLResponse
        do {
            (data, response) = try await transport(request)
        } catch {
            throw JournalAIError.network(error.localizedDescription)
        }
        return try Self.parse(data: data, status: response.statusCode)
    }

    private struct MessageResponse: Decodable {
        struct Block: Decodable {
            let type: String
            let text: String?
        }
        let content: [Block]?
        let stop_reason: String?
    }

    private struct ErrorResponse: Decodable {
        struct Detail: Decodable {
            let type: String?
            let message: String?
        }
        let error: Detail?
    }

    static func parse(data: Data, status: Int) throws -> String {
        guard (200..<300).contains(status) else {
            let message = (try? JSONDecoder().decode(ErrorResponse.self, from: data))?.error?.message ?? ""
            switch status {
            case 401, 403: throw JournalAIError.invalidKey
            case 429: throw JournalAIError.rateLimited
            default: throw JournalAIError.server(status, message)
            }
        }
        guard let decoded = try? JSONDecoder().decode(MessageResponse.self, from: data) else {
            throw JournalAIError.emptyResponse
        }
        // Reddedilen istekte içerik boş ya da yarım olabilir; içeriği okumadan önce bakılır.
        if decoded.stop_reason == "refusal" {
            throw JournalAIError.refused
        }
        let text = (decoded.content ?? [])
            .filter { $0.type == "text" }
            .compactMap(\.text)
            .joined()
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw JournalAIError.emptyResponse }
        return text
    }
}
