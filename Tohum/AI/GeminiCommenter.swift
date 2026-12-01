import Foundation

/// Kullanıcının kendi Gemini API anahtarıyla, telefondan doğrudan Google'a istek gönderir.
struct GeminiCommenter: JournalCommenter {
    var apiKey: String
    var model: String
    var transport: AIHTTPTransport = AnthropicCommenter.urlSessionTransport

    func makeRequest(for input: JournalAIInput) throws -> URLRequest {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._"))
        let safeModel = model.addingPercentEncoding(withAllowedCharacters: allowed) ?? model
        guard let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(safeModel):generateContent") else {
            throw JournalAIError.server(0, model)
        }
        let body: [String: Any] = [
            "system_instruction": ["parts": [["text": JournalAIPrompt.instructions]]],
            "contents": [
                ["role": "user", "parts": [["text": JournalAIPrompt.userMessage(for: input)]]]
            ],
        ]
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 60
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        // Anahtar adres satırında değil başlıkta gider; böylece kayıtlara düşmez.
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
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

    private struct GenerateResponse: Decodable {
        struct Candidate: Decodable {
            struct Content: Decodable {
                struct Part: Decodable { let text: String? }
                let parts: [Part]?
            }
            let content: Content?
            let finishReason: String?
        }
        struct Feedback: Decodable { let blockReason: String? }
        let candidates: [Candidate]?
        let promptFeedback: Feedback?
    }

    static func parse(data: Data, status: Int) throws -> String {
        // Google geçersiz anahtarı 400 ile bildirir.
        if status == 400, String(data: data, encoding: .utf8)?.contains("API_KEY_INVALID") == true {
            throw JournalAIError.invalidKey
        }
        try AIHTTPError.check(data: data, status: status)
        guard let decoded = try? JSONDecoder().decode(GenerateResponse.self, from: data) else {
            throw JournalAIError.emptyResponse
        }
        if decoded.promptFeedback?.blockReason != nil {
            throw JournalAIError.refused
        }
        let candidate = decoded.candidates?.first
        let text = (candidate?.content?.parts ?? [])
            .compactMap(\.text)
            .joined()
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty, let reason = candidate?.finishReason, ["SAFETY", "PROHIBITED_CONTENT", "BLOCKLIST"].contains(reason) {
            throw JournalAIError.refused
        }
        guard !text.isEmpty else { throw JournalAIError.emptyResponse }
        return text
    }
}
