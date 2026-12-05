import Foundation

/// A published release: what a check finds and what Update Now installs.
nonisolated struct Release: Codable, Equatable, Sendable {
    let version: AppVersion
    /// The release page on GitHub (release notes, manual download).
    let pageURL: URL
    let diskImageURL: URL
    /// The disk image's size in bytes, as GitHub lists it; the download must match.
    let diskImageSize: Int64

    static let repository = "huynguyen-swe/trans-pop"
    static let diskImageName = "TransPop.dmg"
    static let latestAPIURL = URL(string: "https://api.github.com/repos/\(repository)/releases/latest")!
    /// Where users download by hand when the app can't update itself.
    static let latestPageURL = URL(string: "https://github.com/\(repository)/releases/latest")!
}

/// Why a check found nothing to show. Never treated as "an update is available".
nonisolated enum UpdateCheckError: Error, Equatable, Sendable {
    case offline
    case httpStatus(Int)
    /// Not JSON, no tag, a draft or pre-release, or a tag that isn't a version.
    case unreadable
    /// The release has no `TransPop.dmg`.
    case noDiskImage
    case other(String)

    /// For "Couldn't check for updates (‹reason›)."
    var reason: String {
        switch self {
        case .offline: "you're offline"
        case .httpStatus(403), .httpStatus(429): "GitHub is limiting requests; try again later"
        case .httpStatus(404): "no release found"
        case .httpStatus(let code): "GitHub answered HTTP \(code)"
        case .unreadable: "unexpected answer from GitHub"
        case .noDiskImage: "the latest release has no \(Release.diskImageName)"
        case .other(let text): text
        }
    }
}

/// Reads GitHub's "latest release" answer.
nonisolated enum ReleaseParser {
    private struct GitHubRelease: Decodable {
        let tag_name: String?
        let html_url: String?
        let draft: Bool?
        let prerelease: Bool?
        let assets: [Asset]?
    }

    private struct Asset: Decodable {
        let name: String?
        let browser_download_url: String?
        let size: Int64?
    }

    static func parse(_ data: Data) throws(UpdateCheckError) -> Release {
        guard let release = try? JSONDecoder().decode(GitHubRelease.self, from: data),
              release.draft != true, release.prerelease != true,
              let tag = release.tag_name, let version = AppVersion(tag),
              let page = release.html_url.flatMap(URL.init(string:)), page.scheme == "https" else {
            throw .unreadable
        }
        guard let asset = release.assets?.first(where: { $0.name == Release.diskImageName }),
              let url = asset.browser_download_url.flatMap(URL.init(string:)), url.scheme == "https",
              let size = asset.size, size > 0 else {
            throw .noDiskImage
        }
        return Release(version: version, pageURL: page, diskImageURL: url, diskImageSize: size)
    }
}

/// Finds the latest release.
protocol ReleaseFetching: Sendable {
    func latestRelease() async throws(UpdateCheckError) -> Release
}

/// Asks GitHub's API, without a token. GitHub sees the IP and the `User-Agent` (app version), nothing else.
nonisolated struct GitHubReleaseFetcher: ReleaseFetching {
    private let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 20
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: configuration)
    }()

    static var userAgent: String { "TransPop/\(AppVersion.current)" }

    func latestRelease() async throws(UpdateCheckError) -> Release {
        var request = URLRequest(url: Release.latestAPIURL)
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch let error as URLError where [.notConnectedToInternet, .networkConnectionLost, .dataNotAllowed].contains(error.code) {
            throw .offline
        } catch {
            throw .other(error.localizedDescription)
        }
        guard let http = response as? HTTPURLResponse else { throw .unreadable }
        guard http.statusCode == 200 else { throw .httpStatus(http.statusCode) }
        return try ReleaseParser.parse(data)
    }
}
