import Foundation

/// A `RewriteModel` backed by the user's own LLM service, in the widely supported chat completions
/// format: `POST <API URL>/chat/completions` with `{"model", "messages": [system, user],
/// "temperature": 0, "max_tokens"}`; the answer is `choices[0].message.content`.
///
/// The answer is plain text, not structured output: `response_format` support differs between
/// servers, and the output rules do the real checking. An answer cut off at `max_tokens`
/// (`finish_reason: "length"`) is not used.
struct ChatCompletionsModel: RewriteModel {
    static let timeout: TimeInterval = 20

    private let configuration: CustomLLMConfiguration
    private let client: HTTPClient

    init(configuration: CustomLLMConfiguration, client: HTTPClient = CustomLLMHTTPClient()) {
        self.configuration = configuration
        self.client = client
    }

    var capacity: ModelCapacity { .customLLM }

    /// Always usable as far as availability goes; settings problems surface as `serviceRefused`.
    var unavailability: ModelUnavailability? { nil }
    /// The service decides; nothing is filtered out beforehand.
    func supports(_ language: Language) -> Bool { true }
    func prewarm() {}

    func respond(to request: TaggedPrompt.Request) async throws -> String {
        let urlRequest = try makeRequest(request)
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await client.data(for: urlRequest)
        } catch let error as URLError {
            if error.code == .cancelled { throw CancellationError() }
            throw RewriteModelError.serviceUnreachable(Self.describe(error))
        }
        guard let http = response as? HTTPURLResponse else { throw RewriteModelError.serviceRefused(.unreadableAnswer) }
        switch http.statusCode {
        case 200..<300:
            return try Self.parse(data)
        case 401, 403:
            throw RewriteModelError.serviceRefused(.keyRefused)
        case 404:
            throw RewriteModelError.serviceRefused(.notFound)
        case 408, 429, 500...599:
            throw RewriteModelError.serviceUnreachable("HTTP \(http.statusCode)")
        default:
            throw RewriteModelError.serviceRefused(.badRequest("HTTP \(http.statusCode)" + Self.serviceMessage(data).map { ", \($0)" } .orEmpty))
        }
    }

    func makeRequest(_ request: TaggedPrompt.Request) throws -> URLRequest {
        let endpoint: URL
        switch configuration.endpoint() {
        case .success(let url): endpoint = url
        case .failure(.empty): throw RewriteModelError.serviceRefused(.notConfigured)
        case .failure(let problem): throw RewriteModelError.serviceRefused(.invalidURL(problem))
        }
        guard !configuration.trimmedModel.isEmpty else { throw RewriteModelError.serviceRefused(.notConfigured) }

        var urlRequest = URLRequest(url: endpoint, timeoutInterval: Self.timeout)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let key = configuration.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if !key.isEmpty {
            urlRequest.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        }
        let body = RequestBody(
            model: configuration.trimmedModel,
            messages: [.init(role: "system", content: request.instructions), .init(role: "user", content: request.prompt)],
            temperature: 0,
            max_tokens: request.maximumResponseTokens
        )
        urlRequest.httpBody = try JSONEncoder().encode(body)
        return urlRequest
    }

    // MARK: - Body and answer

    private struct RequestBody: Encodable {
        struct Message: Encodable {
            var role: String
            var content: String
        }
        var model: String
        var messages: [Message]
        var temperature: Double
        var max_tokens: Int
    }

    private struct ResponseBody: Decodable {
        struct Choice: Decodable {
            struct Message: Decodable { var content: String? }
            var message: Message?
            var finish_reason: String?
        }
        var choices: [Choice]
    }

    static func parse(_ data: Data) throws -> String {
        guard let body = try? JSONDecoder().decode(ResponseBody.self, from: data),
              let choice = body.choices.first,
              let content = choice.message?.content else {
            throw RewriteModelError.serviceRefused(.unreadableAnswer)
        }
        if choice.finish_reason == "length" { throw RewriteModelError.cutOff }
        return content
    }

    /// The service's own error text (`{"error": {"message": …}}` or `{"error": "…"}`), shortened.
    static func serviceMessage(_ data: Data) -> String? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        let message = (object["error"] as? [String: Any])?["message"] as? String ?? object["error"] as? String
            ?? object["message"] as? String
        guard let message, !message.isEmpty else { return nil }
        return message.count > 120 ? String(message.prefix(119)) + "…" : message
    }

    private static func describe(_ error: URLError) -> String {
        switch error.code {
        case .notConnectedToInternet, .networkConnectionLost: "offline"
        case .timedOut: "timed out"
        case .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed: "can't connect"
        default: "network error \(error.code.rawValue)"
        }
    }
}

private extension Optional where Wrapped == String {
    var orEmpty: String { self ?? "" }
}

/// Ephemeral session for the custom LLM: no cookies, no cache, nothing on disk. (Unlike Google's
/// session, no TLS cap: that workaround is specific to Google.)
struct CustomLLMHTTPClient: HTTPClient {
    private static let session = URLSession(configuration: .ephemeral)

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        try await Self.session.data(for: request)
    }
}
