import Foundation
import Testing
@testable import TransPop

/// Returns a fixed body with a given status and Content-Type.
final class AudioStubClient: HTTPClient {
    let status: Int
    let contentType: String
    let body: Data
    private(set) var lastRequest: URLRequest?

    init(status: Int = 200, contentType: String = "audio/mpeg", body: Data = Data([0xFF, 0xF3, 0x44, 0xC4])) {
        self.status = status
        self.contentType = contentType
        self.body = body
    }

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        lastRequest = request
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: ["Content-Type": contentType])!
        return (body, response)
    }
}

struct GoogleSpeechTests {
    @Test func buildsTheTTSRequest() throws {
        let request = GoogleSpeech.makeRequest(text: "C++ & run", language: "zh-CN", timeout: 4)
        let url = try #require(request.url?.absoluteString)
        #expect(url.hasPrefix("https://translate.google.com/translate_tts?"))
        #expect(url.contains("tl=zh-CN"))
        #expect(url.contains("q=C%2B%2B%20%26%20run"))
        #expect(url.contains("client=gtx"))
        #expect(request.value(forHTTPHeaderField: "User-Agent")?.hasPrefix("Mozilla/5.0") == true)
        #expect(request.timeoutInterval == 4)
    }

    @Test func returnsAudioData() async throws {
        let client = AudioStubClient()
        let audio = try await GoogleSpeech(client: client).audio(for: "floor", language: "en")
        #expect(audio == client.body)
    }

    @Test func rejectsNonAudioResponses() async {
        for client in [
            AudioStubClient(status: 429, contentType: "text/html"),
            AudioStubClient(status: 200, contentType: "text/html", body: Data("<html>".utf8)),
            AudioStubClient(status: 200, contentType: "audio/mpeg", body: Data()),
        ] {
            await #expect(throws: TranslationError.unexpectedResponse) {
                try await GoogleSpeech(client: client).audio(for: "floor", language: "en")
            }
        }
    }
}
