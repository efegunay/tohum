import Foundation

/// Kullanıcının kendi OpenAI API anahtarıyla, telefondan doğrudan OpenAI'ye istek gönderir.
struct OpenAICommenter: JournalCommenter {
    static let endpoint = URL(string: "https://api.openai.com/v1/chat/completions")!

    var apiKey: String
    var model: String
    var transport: AIHTTPTransport = AnthropicCommenter.urlSessionTransport

    func makeRequest(for input: JournalAIInput) throws -> URLRequest {
        try makeRequest(instructions: JournalAIPrompt.instructions, message: JournalAIPrompt.userMessage(for: input))
    }

    func makeRequest(instructions: String, message: String) throws -> URLRequest {
        let body: [String: Any] = [
            "model": model,
            "messages": [
                ["role": "system", "content": instructions],
                ["role": "user", "content": message],
            ],
        ]
        var request = URLRequest(url: Self.endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 60
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "authorization")
        request.httpBody = try JSONSerialization.data(withJSONObject: body, options: [.sortedKeys])
        return request
    }

    func respond(instructions: String, message: String) async throws -> String {
        let request = try makeRequest(instructions: instructions, message: message)
        let data: Data
        let response: HTTPURLResponse
        do {
            (data, response) = try await transport(request)
        } catch {
            throw JournalAIError.network(error.localizedDescription)
        }
        return try Self.parse(data: data, status: response.statusCode)
    }

    private struct ChatResponse: Decodable {
        struct Choice: Decodable {
            struct Message: Decodable {
                let content: String?
                let refusal: String?
            }
            let message: Message?
        }
        let choices: [Choice]?
    }

    static func parse(data: Data, status: Int) throws -> String {
        try AIHTTPError.check(data: data, status: status)
        guard let decoded = try? JSONDecoder().decode(ChatResponse.self, from: data),
              let message = decoded.choices?.first?.message else {
            throw JournalAIError.emptyResponse
        }
        let text = (message.content ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty, let refusal = message.refusal, !refusal.isEmpty {
            throw JournalAIError.refused
        }
        guard !text.isEmpty else { throw JournalAIError.emptyResponse }
        return text
    }
}

/// Sağlayıcıların ortak hata biçimi: `{"error": {"message": "..."}}`.
enum AIHTTPError {
    private struct Body: Decodable {
        struct Detail: Decodable { let message: String? }
        let error: Detail?
    }

    static func check(data: Data, status: Int) throws {
        guard !(200..<300).contains(status) else { return }
        let message = (try? JSONDecoder().decode(Body.self, from: data))?.error?.message ?? ""
        switch status {
        case 401, 403: throw JournalAIError.invalidKey
        case 429: throw JournalAIError.rateLimited
        default: throw JournalAIError.server(status, message)
        }
    }
}
