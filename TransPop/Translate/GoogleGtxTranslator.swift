import Foundation

/// Minimal HTTP abstraction so tests can supply canned responses.
protocol HTTPClient {
    func data(for request: URLRequest) async throws -> (Data, URLResponse)
}

/// Ephemeral session: no cookies, no cache, nothing persisted to disk.
struct URLSessionHTTPClient: HTTPClient {
    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        // Requests from app bundles over TLS 1.3 get Google's "unusual traffic" 429 page, while the
        // identical request from a command-line tool or over TLS 1.2 succeeds (tested 2026-11-29 on
        // macOS 27). Capping at TLS 1.2 avoids the block; the connection is still encrypted with
        // modern cipher suites.
        configuration.tlsMaximumSupportedProtocolVersion = .TLSv12
        return URLSession(configuration: configuration)
    }()

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        try await Self.session.data(for: request)
    }
}

/// Google Translate's unofficial `client=gtx` endpoint (no API key).
///
/// The text goes in a form-encoded POST body, so long selections never hit URL length limits.
/// Single words additionally request dictionary data in the same round trip.
struct GoogleGtxTranslator: Translator {
    static let endpoint = URL(string: "https://translate.google.com/translate_a/single")!
    static let userAgent =
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Safari/537.36"
    static let maxWordLength = 40

    private let client: HTTPClient
    private let timeout: TimeInterval

    init(client: HTTPClient = URLSessionHTTPClient(), timeout: TimeInterval = 6) {
        self.client = client
        self.timeout = timeout
    }

    func translate(_ text: String, from: String, to: String) async throws -> Translation {
        var translation = try await fetchTranslation(text, from: from, to: to)

        // Google only returns phonetics for lowercase words ("floor" has them, "Floor" doesn't).
        // For a capitalized word, ask once more for the lowercase form's phonetics only.
        let lowercased = text.lowercased()
        if var word = translation.word, word.phonetic == nil, lowercased != text {
            word.phonetic = await fetchPhonetic(lowercased, from: from, to: to)
            translation.word = word
        }
        return translation
    }

    private func fetchTranslation(_ text: String, from: String, to: String) async throws -> Translation {
        let request = Self.makeRequest(text: text, from: from, to: to, timeout: timeout)

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await client.data(for: request)
        } catch let error as URLError {
            throw Self.map(error)
        }

        guard let http = response as? HTTPURLResponse else { throw TranslationError.unexpectedResponse }
        do {
            if http.statusCode == 429 { throw TranslationError.rateLimited }
            guard (200..<300).contains(http.statusCode) else { throw TranslationError.httpStatus(http.statusCode) }
            return try Self.parse(data, query: text)
        } catch {
            Self.logFailure(error, response: http, data: data)
            throw error
        }
    }

    /// Phonetics only; failures are ignored because the translation is already there.
    private func fetchPhonetic(_ word: String, from: String, to: String) async -> String? {
        let request = Self.makeRequest(text: word, from: from, to: to, timeout: timeout, phoneticOnly: true)
        guard let (data, response) = try? await client.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let parsed = try? JSONDecoder().decode(GtxResponse.self, from: data) else { return nil }
        return parsed.sentences?.compactMap(\.srcTranslit).first { !$0.isEmpty }
    }

    /// Debug builds print what Google actually sent, to tell real rate limiting from parsing problems.
    private static func logFailure(_ error: Error, response: HTTPURLResponse, data: Data) {
        #if DEBUG
        let contentType = response.value(forHTTPHeaderField: "Content-Type") ?? "-"
        let preview = String(decoding: data.prefix(160), as: UTF8.self).replacingOccurrences(of: "\n", with: " ")
        print("[gtx] \(error) · HTTP \(response.statusCode) · \(contentType) · \(data.count) B · \(preview)")
        fflush(stdout)
        #endif
    }

    // MARK: - Request

    /// - Parameter phoneticOnly: Request only the transliteration (`dt=rm`), nothing else.
    static func makeRequest(text: String, from: String, to: String, timeout: TimeInterval, phoneticOnly: Bool = false) -> URLRequest {
        var components = URLComponents(url: endpoint, resolvingAgainstBaseURL: false)!
        var items: [URLQueryItem] = [
            URLQueryItem(name: "client", value: "gtx"),
            URLQueryItem(name: "sl", value: from),
            URLQueryItem(name: "tl", value: to),
            URLQueryItem(name: "dt", value: phoneticOnly ? "rm" : "t"),
            URLQueryItem(name: "dj", value: "1"),
            URLQueryItem(name: "ie", value: "UTF-8"),
            URLQueryItem(name: "oe", value: "UTF-8"),
        ]
        if !phoneticOnly, isSingleWord(text) {
            items += [
                // Part-of-speech labels in the target language ("danh từ" when translating into
                // Vietnamese), as Google Translate shows them; definitions stay in the source language.
                URLQueryItem(name: "hl", value: to),
                URLQueryItem(name: "dt", value: "bd"),
                URLQueryItem(name: "dt", value: "md"),
                URLQueryItem(name: "dt", value: "ex"),
                URLQueryItem(name: "dt", value: "rm"),
            ]
        }
        components.queryItems = items

        var request = URLRequest(url: components.url!, timeoutInterval: timeout)
        request.httpMethod = "POST"
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("application/x-www-form-urlencoded;charset=UTF-8", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data("q=\(formEncode(text))".utf8)
        return request
    }

    /// One token of letters, short enough to be a dictionary word.
    static func isSingleWord(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= maxWordLength else { return false }
        guard trimmed.rangeOfCharacter(from: .whitespacesAndNewlines) == nil else { return false }
        return trimmed.unicodeScalars.contains { CharacterSet.letters.contains($0) }
    }

    /// Percent-encodes everything except unreserved characters. In particular `+` becomes `%2B`,
    /// because form decoding would otherwise turn it into a space ("C++" → "C  ").
    static func formEncode(_ text: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        // `alphanumerics` includes non-ASCII letters; restrict to ASCII so everything else is encoded.
        let asciiAllowed = allowed.intersection(CharacterSet(charactersIn: Unicode.Scalar(0)...Unicode.Scalar(127)))
        return text.addingPercentEncoding(withAllowedCharacters: asciiAllowed) ?? ""
    }

    private static func map(_ error: URLError) -> Error {
        switch error.code {
        case .cancelled:
            CancellationError()
        case .timedOut:
            TranslationError.timedOut
        case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed, .internationalRoamingOff:
            TranslationError.offline
        default:
            TranslationError.networkFailure
        }
    }

    // MARK: - Response

    static func parse(_ data: Data, query: String) throws -> Translation {
        // A blocked client gets an HTML captcha page instead of JSON.
        if let first = data.first(where: { !Character(UnicodeScalar($0)).isWhitespace }), first == UInt8(ascii: "<") {
            throw TranslationError.rateLimited
        }

        let response: GtxResponse
        do {
            response = try JSONDecoder().decode(GtxResponse.self, from: data)
        } catch {
            throw TranslationError.unexpectedResponse
        }

        let sentences = response.sentences ?? []
        let text = sentences.compactMap(\.trans).joined()
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw TranslationError.unexpectedResponse
        }

        var translation = Translation(text: text, detectedSource: response.src, word: nil)
        if isSingleWord(query) {
            let word = wordInfo(from: response, query: query)
            translation.word = word.isEmpty ? nil : word
        }
        return translation
    }

    private static func wordInfo(from response: GtxResponse, query: String) -> WordInfo {
        let sentences = response.sentences ?? []
        let source = sentences.compactMap(\.orig).first?.trimmingCharacters(in: .whitespacesAndNewlines)
            ?? query.trimmingCharacters(in: .whitespacesAndNewlines)
        let phonetic = sentences.compactMap(\.srcTranslit).first { !$0.isEmpty }

        let alternatives: [WordInfo.Alternative] = (response.dict ?? []).flatMap { group in
            (group.entry ?? []).compactMap { entry in
                guard let term = entry.word, !term.isEmpty else { return nil }
                return WordInfo.Alternative(
                    term: term,
                    partOfSpeech: group.pos ?? "",
                    backTranslations: entry.reverseTranslation ?? []
                )
            }
        }

        let definitions: [WordInfo.Definition] = (response.definitions ?? []).flatMap { group in
            (group.entry ?? []).compactMap { entry in
                guard let gloss = entry.gloss, !gloss.isEmpty else { return nil }
                return WordInfo.Definition(partOfSpeech: group.pos ?? "", gloss: gloss, example: entry.example)
            }
        }

        return WordInfo(source: source, phonetic: phonetic, alternatives: alternatives, definitions: definitions)
    }
}

/// The parts of the `dj=1` response we use. Everything is optional so format drift degrades gracefully.
private nonisolated struct GtxResponse: Decodable {
    struct Sentence: Decodable {
        let trans: String?
        let orig: String?
        let srcTranslit: String?

        enum CodingKeys: String, CodingKey {
            case trans, orig
            case srcTranslit = "src_translit"
        }
    }

    struct DictGroup: Decodable {
        struct Entry: Decodable {
            let word: String?
            let reverseTranslation: [String]?

            enum CodingKeys: String, CodingKey {
                case word
                case reverseTranslation = "reverse_translation"
            }
        }

        let pos: String?
        let entry: [Entry]?
    }

    struct DefinitionGroup: Decodable {
        struct Entry: Decodable {
            let gloss: String?
            let example: String?
        }

        let pos: String?
        let entry: [Entry]?
    }

    let sentences: [Sentence]?
    let dict: [DictGroup]?
    let definitions: [DefinitionGroup]?
    let src: String?
}
