import XCTest
@testable import Tohum

final class JournalAITests: XCTestCase {
    private let input = JournalAIInput(
        text: "Bugün yürüyüşe çıktım.",
        moodLabel: "İyi",
        question: "Bugün neyi iyi yaptın?",
        doneHabits: ["Yürüyüş"],
        pendingHabits: ["Kitap oku"]
    )

    private func body(of request: URLRequest) throws -> [String: Any] {
        let data = try XCTUnwrap(request.httpBody)
        return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    func testUserMessageCarriesEntryAndHabits() {
        let message = JournalAIPrompt.userMessage(for: input)
        XCTAssertTrue(message.contains("Ruh hali: İyi"))
        XCTAssertTrue(message.contains("Bugün neyi iyi yaptın?"))
        XCTAssertTrue(message.contains("Yürüyüş"))
        XCTAssertTrue(message.contains("Kitap oku"))
        XCTAssertTrue(message.hasSuffix("Bugün yürüyüşe çıktım."))
    }

    func testAnthropicRequestShape() throws {
        let commenter = AnthropicCommenter(apiKey: "sk-test", model: AISettings.defaultAnthropicModel)
        let request = try commenter.makeRequest(for: input)

        XCTAssertEqual(request.url?.absoluteString, "https://api.anthropic.com/v1/messages")
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.value(forHTTPHeaderField: "x-api-key"), "sk-test")
        XCTAssertEqual(request.value(forHTTPHeaderField: "anthropic-version"), "2026-10-21")
        XCTAssertEqual(request.value(forHTTPHeaderField: "anthropic-beta"), "server-side-fallback-2026-07-01")

        let json = try body(of: request)
        XCTAssertEqual(json["model"] as? String, "claude-opus-5-5")
        XCTAssertEqual(json["fallbacks"] as? String, "default")
        XCTAssertEqual((json["output_config"] as? [String: Any])?["effort"] as? String, "low")
        XCTAssertNil(json["temperature"])
        XCTAssertNil(json["thinking"])
        let messages = try XCTUnwrap(json["messages"] as? [[String: Any]])
        XCTAssertEqual(messages.count, 1)
        XCTAssertEqual(messages.first?["role"] as? String, "user")
        // Anahtar gövdeye girmez, yalnızca başlıkta gider.
        XCTAssertFalse(String(data: request.httpBody ?? Data(), encoding: .utf8)!.contains("sk-test"))
    }

    func testCustomModelSendsNoFallbackParameter() throws {
        let commenter = AnthropicCommenter(apiKey: "sk-test", model: "claude-haiku-5-5")
        let request = try commenter.makeRequest(for: input)
        XCTAssertNil(request.value(forHTTPHeaderField: "anthropic-beta"))
        XCTAssertNil(try body(of: request)["fallbacks"])
    }

    func testParseJoinsTextBlocksAndSkipsThinking() throws {
        let data = Data("""
        {"content":[{"type":"thinking","thinking":""},{"type":"text","text":"Yürüyüş iyi gelmiş. "},{"type":"text","text":"Yarın da dene."}],"stop_reason":"end_turn"}
        """.utf8)
        XCTAssertEqual(try AnthropicCommenter.parse(data: data, status: 200), "Yürüyüş iyi gelmiş. Yarın da dene.")
    }

    func testParseMapsFailures() {
        let refusal = Data(#"{"content":[],"stop_reason":"refusal"}"#.utf8)
        XCTAssertThrowsError(try AnthropicCommenter.parse(data: refusal, status: 200)) {
            XCTAssertEqual($0 as? JournalAIError, .refused)
        }
        let error = Data(#"{"type":"error","error":{"type":"authentication_error","message":"invalid x-api-key"}}"#.utf8)
        XCTAssertThrowsError(try AnthropicCommenter.parse(data: error, status: 401)) {
            XCTAssertEqual($0 as? JournalAIError, .invalidKey)
        }
        XCTAssertThrowsError(try AnthropicCommenter.parse(data: error, status: 429)) {
            XCTAssertEqual($0 as? JournalAIError, .rateLimited)
        }
        XCTAssertThrowsError(try AnthropicCommenter.parse(data: error, status: 529)) {
            XCTAssertEqual($0 as? JournalAIError, .server(529, "invalid x-api-key"))
        }
        XCTAssertThrowsError(try AnthropicCommenter.parse(data: Data(#"{"content":[]}"#.utf8), status: 200)) {
            XCTAssertEqual($0 as? JournalAIError, .emptyResponse)
        }
    }

    func testCommentUsesInjectedTransport() async throws {
        var seen: URLRequest?
        let commenter = AnthropicCommenter(apiKey: "sk-test", model: "claude-opus-5-5") { request in
            seen = request
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (Data(#"{"content":[{"type":"text","text":"Merhaba"}],"stop_reason":"end_turn"}"#.utf8), response)
        }
        let comment = try await commenter.comment(on: input)
        XCTAssertEqual(comment, "Merhaba")
        XCTAssertNotNil(seen)
    }

    func testMissingKeyAndOffAreReported() {
        let emptyKeychain = KeychainStore(service: "com.efegunay.tohum.tests.\(UUID().uuidString)")
        XCTAssertThrowsError(try JournalAI.commenter(provider: .anthropic, keychain: emptyKeychain)) {
            XCTAssertEqual($0 as? JournalAIError, .missingKey)
        }
        XCTAssertThrowsError(try JournalAI.commenter(provider: .off, keychain: emptyKeychain)) {
            XCTAssertEqual($0 as? JournalAIError, .off)
        }
    }

    func testKeychainRoundTrip() {
        let keychain = KeychainStore(service: "com.efegunay.tohum.tests.\(UUID().uuidString)")
        XCTAssertNil(keychain.read(account: "anthropic"))
        XCTAssertTrue(keychain.save("  sk-abc  ", account: "anthropic"))
        XCTAssertEqual(keychain.read(account: "anthropic"), "sk-abc")
        XCTAssertTrue(keychain.save("sk-new", account: "anthropic"))
        XCTAssertEqual(keychain.read(account: "anthropic"), "sk-new")
        XCTAssertTrue(keychain.delete(account: "anthropic"))
        XCTAssertNil(keychain.read(account: "anthropic"))
    }

    func testProviderDefaultsToOff() {
        let defaults = UserDefaults(suiteName: "tohum.tests.\(UUID().uuidString)")!
        XCTAssertEqual(AISettings.provider(defaults: defaults), .off)
        XCTAssertEqual(AISettings.anthropicModel(defaults: defaults), "claude-opus-5-5")
        defaults.set("anthropic", forKey: AISettings.providerKey)
        defaults.set("  claude-haiku-5-5 ", forKey: AISettings.anthropicModelKey)
        XCTAssertEqual(AISettings.provider(defaults: defaults), .anthropic)
        XCTAssertEqual(AISettings.anthropicModel(defaults: defaults), "claude-haiku-5-5")
    }
}
