import Foundation
import Testing
@testable import TransPop

struct CustomLLMConfigurationTests {
    private func endpoint(_ url: String) -> Result<URL, CustomLLMConfiguration.URLProblem> {
        CustomLLMConfiguration(apiURL: url, apiKey: "", model: "m").endpoint()
    }

    @Test func appendsChatCompletionsOnce() throws {
        #expect(try endpoint("https://api.example.com/v1").get().absoluteString == "https://api.example.com/v1/chat/completions")
        #expect(try endpoint("https://api.example.com/v1/").get().absoluteString == "https://api.example.com/v1/chat/completions")
        #expect(try endpoint("https://api.example.com/v1/chat/completions").get().absoluteString == "https://api.example.com/v1/chat/completions")
    }

    @Test func httpsOnlyExceptThisMac() {
        #expect(endpoint("http://192.168.1.20:8080/v1") == .failure(.plainHTTP))
        #expect(endpoint("http://api.example.com/v1") == .failure(.plainHTTP))
        #expect((try? endpoint("http://localhost:11434/v1").get()) != nil)
        #expect((try? endpoint("http://127.0.0.1:8080/v1").get()) != nil)
        #expect((try? endpoint("http://[::1]:8080/v1").get()) != nil)
        #expect(endpoint("ftp://example.com") == .failure(.invalid))
        #expect(endpoint("  ") == .failure(.empty))
    }

    @Test func completeNeedsAURLAndAModel() {
        #expect(CustomLLMConfiguration(apiURL: "https://a.example/v1", apiKey: "", model: "m").isComplete)
        #expect(!CustomLLMConfiguration(apiURL: "https://a.example/v1", apiKey: "k", model: " ").isComplete)
    }
}

@MainActor
struct ChatCompletionsModelTests {
    final class StubClient: HTTPClient {
        var status = 200
        var body = Data()
        var error: Error?
        private(set) var requests: [URLRequest] = []

        func data(for request: URLRequest) async throws -> (Data, URLResponse) {
            requests.append(request)
            if let error { throw error }
            let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
            return (body, response)
        }
    }

    private let configuration = CustomLLMConfiguration(apiURL: "https://api.example.com/v1", apiKey: "secret", model: "small-model")
    private let request = TaggedPrompt.Request(instructions: "Fix.", prompt: "Correct <text-1>x</text-1>", tag: "text-1", maximumResponseTokens: 99)

    private func answer(_ content: String, finish: String = "stop") -> Data {
        try! JSONSerialization.data(withJSONObject: ["choices": [["message": ["role": "assistant", "content": content], "finish_reason": finish]]])
    }

    @Test func sendsTheChatCompletionsRequest() async throws {
        let client = StubClient()
        client.body = answer("She goes home.")
        let text = try await ChatCompletionsModel(configuration: configuration, client: client).respond(to: request)
        #expect(text == "She goes home.")
        let sent = try #require(client.requests.first)
        #expect(sent.url?.absoluteString == "https://api.example.com/v1/chat/completions")
        #expect(sent.httpMethod == "POST")
        #expect(sent.value(forHTTPHeaderField: "Authorization") == "Bearer secret")
        let bodyData = try #require(sent.httpBody)
        let body = try #require(JSONSerialization.jsonObject(with: bodyData) as? [String: Any])
        #expect(body["model"] as? String == "small-model")
        #expect(body["temperature"] as? Double == 0)
        #expect(body["max_tokens"] as? Int == 99)
        let messages = try #require(body["messages"] as? [[String: String]])
        #expect(messages.map { $0["role"] } == ["system", "user"])
        #expect(messages.last?["content"] == "Correct <text-1>x</text-1>")
    }

    @Test func noKeyMeansNoAuthorizationHeader() async throws {
        let client = StubClient()
        client.body = answer("ok")
        var local = configuration
        local.apiKey = ""
        _ = try await ChatCompletionsModel(configuration: local, client: client).respond(to: request)
        #expect(client.requests.first?.value(forHTTPHeaderField: "Authorization") == nil)
    }

    @Test(arguments: [
        (401, RewriteModelError.serviceRefused(.keyRefused)),
        (403, RewriteModelError.serviceRefused(.keyRefused)),
        (404, RewriteModelError.serviceRefused(.notFound)),
        (429, RewriteModelError.serviceUnreachable("HTTP 429")),
        (503, RewriteModelError.serviceUnreachable("HTTP 503")),
    ])
    func mapsStatusCodes(status: Int, expected: RewriteModelError) async {
        let client = StubClient()
        client.status = status
        await #expect(throws: expected) {
            try await ChatCompletionsModel(configuration: configuration, client: client).respond(to: request)
        }
    }

    @Test func badRequestCarriesTheServicesMessage() async {
        let client = StubClient()
        client.status = 400
        client.body = try! JSONSerialization.data(withJSONObject: ["error": ["message": "model not found"]])
        await #expect(throws: RewriteModelError.serviceRefused(.badRequest("HTTP 400, model not found"))) {
            try await ChatCompletionsModel(configuration: configuration, client: client).respond(to: request)
        }
    }

    @Test func cutOffAndUnreadableAnswersAreNotUsed() async {
        let client = StubClient()
        client.body = answer("She goes ho", finish: "length")
        await #expect(throws: RewriteModelError.cutOff) {
            try await ChatCompletionsModel(configuration: configuration, client: client).respond(to: request)
        }
        client.body = Data("<html>".utf8)
        await #expect(throws: RewriteModelError.serviceRefused(.unreadableAnswer)) {
            try await ChatCompletionsModel(configuration: configuration, client: client).respond(to: request)
        }
    }

    @Test func offlineIsUnreachable() async {
        let client = StubClient()
        client.error = URLError(.notConnectedToInternet)
        await #expect(throws: RewriteModelError.serviceUnreachable("offline")) {
            try await ChatCompletionsModel(configuration: configuration, client: client).respond(to: request)
        }
    }

    @Test func settingsProblemsFailBeforeAnyRequest() async {
        let client = StubClient()
        let plainHTTP = CustomLLMConfiguration(apiURL: "http://example.com/v1", apiKey: "", model: "m")
        await #expect(throws: RewriteModelError.serviceRefused(.invalidURL(.plainHTTP))) {
            try await ChatCompletionsModel(configuration: plainHTTP, client: client).respond(to: request)
        }
        let noModel = CustomLLMConfiguration(apiURL: "https://a.example/v1", apiKey: "", model: "")
        await #expect(throws: RewriteModelError.serviceRefused(.notConfigured)) {
            try await ChatCompletionsModel(configuration: noModel, client: client).respond(to: request)
        }
        #expect(client.requests.isEmpty)
    }
}

@MainActor
struct CustomLLMFallbackTests {
    private func failing(_ error: RewriteModelError) -> StubRewriteModel {
        StubRewriteModel { _ in throw error }
    }

    @Test func grammarUsesTheCustomLLMWhenChosen() async throws {
        let custom = StubRewriteModel { StubRewriteModel.echo($0).replacingOccurrences(of: "goes", with: "go") }
        let service = GrammarFixService(rewriter: ModelRewriter(model: StubRewriteModel()),
                                        customRewriter: { ModelRewriter(model: custom) })
        let result = try await service.fix("They goes home after school every day.")
        #expect(result.engine == .customLLM)
        #expect(result.text == "They go home after school every day.")
    }

    @Test func grammarReportsAnUnreachableLLMWithoutFallingBack() async {
        let apple = StubRewriteModel { _ in Issue.record("Apple Intelligence must not stand in"); return "" }
        let service = GrammarFixService(rewriter: ModelRewriter(model: apple),
                                        customRewriter: { ModelRewriter(model: self.failing(.serviceUnreachable("offline"))) })
        await #expect(throws: GrammarFixError.serviceUnreachable("offline")) {
            try await service.fix("They goes home after school every day.")
        }
        #expect(apple.requests.isEmpty)
    }

    @Test func grammarShowsSettingsProblemsWithoutFallback() async {
        let apple = StubRewriteModel { _ in Issue.record("no fallback for a wrong key"); return "" }
        let service = GrammarFixService(rewriter: ModelRewriter(model: apple),
                                        customRewriter: { ModelRewriter(model: self.failing(.serviceRefused(.keyRefused))) })
        await #expect(throws: GrammarFixError.service(.keyRefused)) {
            try await service.fix("They goes home after school every day.")
        }
        #expect(GrammarFixError.service(.keyRefused).localizedDescription == "The API key was refused.")
    }

    @Test func polishReportsAnUnreachableLLMWithoutFallingBack() async {
        let apple = StubRewriteModel { _ in Issue.record("Apple Intelligence must not stand in"); return "" }
        let service = PolishService(rewriter: ModelRewriter(model: apple),
                                    customRewriter: { ModelRewriter(model: self.failing(.serviceUnreachable("HTTP 503"))) })
        await #expect(throws: PolishError.serviceUnreachable("HTTP 503")) {
            try await service.polish("I am writing to tell you about the meeting next week.")
        }
        #expect(PolishError.serviceUnreachable("HTTP 503").localizedDescription == "Your LLM couldn't be reached (HTTP 503). Try again later.")
    }

    @Test func limitsComeFromTheChosenEngine() async throws {
        let long = String(repeating: "They goes home after school every day. ", count: 300) // ~11,700 characters
        let custom = StubRewriteModel { StubRewriteModel.echo($0).replacingOccurrences(of: "goes", with: "go") }
        custom.capacity = .customLLM
        let withLLM = GrammarFixService(rewriter: ModelRewriter(model: StubRewriteModel()),
                                        customRewriter: { ModelRewriter(model: custom) })
        let result = try await withLLM.fix(long)
        #expect(result.engine == .customLLM)
        #expect(!result.text.contains("goes"))
        // Pieces follow the custom LLM's size, not Apple Intelligence's.
        #expect(custom.requests.count == Int((Double(long.count) / Double(ModelCapacity.customLLM.maxPieceLength)).rounded(.up)))

        let withApple = GrammarFixService(rewriter: ModelRewriter(model: StubRewriteModel()))
        await #expect(throws: GrammarFixError.tooLong(5_000)) { try await withApple.fix(long) }

        let tooLongForLLM = String(repeating: "a", count: ModelCapacity.customLLM.maxTextLength + 1)
        await #expect(throws: PolishError.tooLong(20_000)) {
            try await PolishService(customRewriter: { ModelRewriter(model: custom) }).polish(tooLongForLLM)
        }
    }
}

@MainActor
struct KeychainStoreTests {
    @Test func savesReadsAndDeletes() {
        let store = KeychainStore(service: "local.transpop.TransPopTests", account: UUID().uuidString)
        defer { store.delete() }
        #expect(store.read() == nil)
        #expect(store.write("first"))
        #expect(store.write("second"))
        #expect(store.read() == "second")
        #expect(store.write(""))
        #expect(store.read() == nil)
    }
}
