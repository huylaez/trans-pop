import Foundation
import Security

/// Decides whether a downloaded app may replace the installed one. Its signature must satisfy the
/// requirement every release is signed to (`scripts/make-dmg.sh`): someone who could change the
/// release files still can't sign with the certificate's private key.
nonisolated enum UpdateVerifier {
    static let bundleIdentifier = "local.transpop.TransPop"
    /// The designated requirement of every release; a unit test checks it against `CERTIFICATE_SHA1`
    /// in `scripts/make-dmg.sh`, so the two can't drift apart.
    static let requirement = #"identifier "local.transpop.TransPop" and certificate leaf = H"2cfd3cdefb7909db5d54b88e7a0bbbb1437011e0""#

    /// Every check, signature first.
    @concurrent
    static func verify(app: URL, expectedVersion: AppVersion, currentVersion: AppVersion) async throws(UpdateInstallError) {
        try checkSignature(of: app)
        guard let info = NSDictionary(contentsOf: app.appending(path: "Contents/Info.plist")) as? [String: Any] else {
            throw .wrongApp
        }
        try checkBundle(info: info, expectedVersion: expectedVersion, currentVersion: currentVersion)
    }

    /// The whole bundle is intact (every file, every architecture, nested code) and signed to `requirement`.
    static func checkSignature(of app: URL, requirement: String = requirement) throws(UpdateInstallError) {
        var staticCode: SecStaticCode?
        guard SecStaticCodeCreateWithPath(app as CFURL, [], &staticCode) == errSecSuccess, let staticCode else {
            throw .badSignature
        }
        var secRequirement: SecRequirement?
        guard SecRequirementCreateWithString(requirement as CFString, [], &secRequirement) == errSecSuccess,
              let secRequirement else {
            throw .badSignature
        }
        let flags = SecCSFlags(rawValue: UInt32(kSecCSStrictValidate | kSecCSCheckAllArchitectures | kSecCSCheckNestedCode))
        guard SecStaticCodeCheckValidity(staticCode, flags, secRequirement) == errSecSuccess else {
            throw .badSignature
        }
    }

    /// The right app, the version the release says, and newer than the running one (no downgrades).
    static func checkBundle(info: [String: Any], expectedVersion: AppVersion,
                            currentVersion: AppVersion) throws(UpdateInstallError) {
        guard info["CFBundleIdentifier"] as? String == bundleIdentifier else { throw .wrongApp }
        guard let version = (info["CFBundleShortVersionString"] as? String).flatMap(AppVersion.init),
              version == expectedVersion else {
            throw .wrongVersion
        }
        guard version > currentVersion else { throw .notNewer }
    }
}

/// Why Update Now stopped. Nothing is replaced in any of these cases.
nonisolated enum UpdateInstallError: Error, Equatable, Sendable {
    case download(String)
    case sizeMismatch
    case diskImage
    case copy
    case badSignature
    case wrongApp
    case wrongVersion
    case notNewer
    case replace(String)

    /// For "Couldn't install the update (‹reason›)."
    var reason: String {
        switch self {
        case .download(let text): "download failed: \(text)"
        case .sizeMismatch: "the download is incomplete"
        case .diskImage: "the disk image couldn't be opened"
        case .copy: "the app couldn't be copied from the disk image"
        case .badSignature: "the downloaded app isn't signed by TransPop"
        case .wrongApp: "the download isn't TransPop"
        case .wrongVersion: "the downloaded version doesn't match the release"
        case .notNewer: "the download isn't newer than this version"
        case .replace(let text): "couldn't replace the app: \(text)"
        }
    }
}
