import Foundation
import Testing
@testable import TransPop

struct AppVersionTests {
    @Test func comparesPartByPartAsNumbers() {
        #expect(AppVersion("0.4.10")! > AppVersion("0.4.9")!)
        #expect(AppVersion("0.5")! > AppVersion("0.4.99")!)
        #expect(AppVersion("1.0")! > AppVersion("0.9.9")!)
        #expect(AppVersion("0.4.1")! < AppVersion("0.4.2")!)
    }

    @Test func trailingZerosAndTagPrefixDontMatter() {
        #expect(AppVersion("0.5") == AppVersion("0.5.0"))
        #expect(AppVersion("v0.4.1") == AppVersion("0.4.1"))
        #expect(Set([AppVersion("0.5")!, AppVersion("0.5.0")!]).count == 1)
        #expect(!(AppVersion("0.5")! < AppVersion("0.5.0")!))
        #expect(AppVersion("v0.4.1")?.description == "0.4.1")
    }

    @Test func junkIsNotAVersion() {
        for text in ["", "v", "0.4.1-beta", "0..1", "1.2.3.4.5", "latest", "0.4.x", "-1", "٣.٤"] {
            #expect(AppVersion(text) == nil, "\(text)")
        }
    }

    @Test func roundTripsThroughJSON() throws {
        let data = try JSONEncoder().encode(AppVersion("0.4.10")!)
        #expect(try JSONDecoder().decode(AppVersion.self, from: data) == AppVersion("0.4.10"))
    }
}

struct ReleaseParserTests {
    private func json(tag: String? = "v0.5", draft: Bool = false, prerelease: Bool = false,
                      assets: String = #"[{"name":"TransPop.dmg","browser_download_url":"https://github.com/huynguyen-swe/trans-pop/releases/download/v0.5/TransPop.dmg","size":6082000}]"#) -> Data {
        let tagField = tag.map { #""tag_name":"\#($0)","# } ?? ""
        return Data("""
            {\(tagField)"html_url":"https://github.com/huynguyen-swe/trans-pop/releases/tag/v0.5",
             "draft":\(draft),"prerelease":\(prerelease),"body":"Notes","assets":\(assets)}
            """.utf8)
    }

    @Test func readsVersionPageAndDiskImage() throws {
        let release = try ReleaseParser.parse(json())
        #expect(release.version == AppVersion("0.5"))
        #expect(release.pageURL.absoluteString == "https://github.com/huynguyen-swe/trans-pop/releases/tag/v0.5")
        #expect(release.diskImageURL.lastPathComponent == "TransPop.dmg")
        #expect(release.diskImageSize == 6_082_000)
    }

    @Test func missingOrBadTagIsUnreadable() {
        #expect(throws: UpdateCheckError.unreadable) { try ReleaseParser.parse(json(tag: nil)) }
        #expect(throws: UpdateCheckError.unreadable) { try ReleaseParser.parse(json(tag: "nightly")) }
    }

    @Test func draftsAndPreReleasesAreNeverUpdates() {
        #expect(throws: UpdateCheckError.unreadable) { try ReleaseParser.parse(json(draft: true)) }
        #expect(throws: UpdateCheckError.unreadable) { try ReleaseParser.parse(json(prerelease: true)) }
    }

    @Test func aReleaseWithoutTheDiskImageIsNoUpdate() {
        #expect(throws: UpdateCheckError.noDiskImage) { try ReleaseParser.parse(json(assets: "[]")) }
        #expect(throws: UpdateCheckError.noDiskImage) {
            try ReleaseParser.parse(json(assets: #"[{"name":"Other.zip","browser_download_url":"https://example.com/a","size":10}]"#))
        }
        #expect(throws: UpdateCheckError.noDiskImage) {
            try ReleaseParser.parse(json(assets: #"[{"name":"TransPop.dmg","browser_download_url":"http://example.com/a","size":10}]"#))
        }
    }

    @Test func notJSONIsUnreadable() {
        #expect(throws: UpdateCheckError.unreadable) { try ReleaseParser.parse(Data("<html>".utf8)) }
    }
}

struct UpdateScheduleTests {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)
    private let day: TimeInterval = 24 * 60 * 60

    @Test func dueSevenDaysAfterTheLastCheck() {
        #expect(!UpdateSchedule.isDue(lastCheck: start, firstLaunch: start, now: start + 6 * day))
        #expect(UpdateSchedule.isDue(lastCheck: start, firstLaunch: start, now: start + 7 * day))
    }

    @Test func theFirstCheckWaitsSevenDaysFromTheFirstLaunch() {
        #expect(!UpdateSchedule.isDue(lastCheck: nil, firstLaunch: start, now: start))
        #expect(!UpdateSchedule.isDue(lastCheck: nil, firstLaunch: start, now: start + 6.9 * day))
        #expect(UpdateSchedule.isDue(lastCheck: nil, firstLaunch: start, now: start + 7 * day))
    }

    @Test func aClockSetBackIsDue() {
        #expect(UpdateSchedule.isDue(lastCheck: start, firstLaunch: start, now: start - day))
    }
}

/// Counts requests and answers with a fixed release (or error).
private nonisolated final class FakeFetcher: ReleaseFetching, @unchecked Sendable {
    private let lock = NSLock()
    private var _requests = 0
    private var _answer: Result<Release, UpdateCheckError>

    init(_ answer: Result<Release, UpdateCheckError>) { _answer = answer }

    var requests: Int { lock.withLock { _requests } }
    func answer(_ answer: Result<Release, UpdateCheckError>) { lock.withLock { _answer = answer } }

    func latestRelease() async throws(UpdateCheckError) -> Release {
        let answer = lock.withLock { _requests += 1; return _answer }
        return try answer.get()
    }
}

@MainActor
struct UpdateControllerTests {
    private let day: TimeInterval = 24 * 60 * 60
    private let launch = Date(timeIntervalSince1970: 1_800_000_000)

    private static func release(_ version: String) -> Release {
        Release(version: AppVersion(version)!, pageURL: URL(string: "https://github.com/x/y/releases/tag/v\(version)")!,
                diskImageURL: URL(string: "https://github.com/x/y/releases/download/v\(version)/TransPop.dmg")!,
                diskImageSize: 100)
    }

    private final class Clock { var now: Date; init(_ now: Date) { self.now = now } }

    private func makeController(fetcher: FakeFetcher, clock: Clock, defaults: UserDefaults? = nil,
                                current: String = "0.4.1") -> (UpdateController, UserDefaults) {
        let defaults = defaults ?? UserDefaults(suiteName: "TransPopTests-\(UUID().uuidString)")!
        let controller = UpdateController(defaults: defaults, fetcher: fetcher, currentVersion: AppVersion(current)!,
                                          installAvailability: .available, bundleURL: URL(fileURLWithPath: "/tmp/TransPop.app"),
                                          now: { clock.now })
        return (controller, defaults)
    }

    @Test func automaticChecksAreOnByDefault() {
        let (controller, _) = makeController(fetcher: FakeFetcher(.success(Self.release("0.5"))), clock: Clock(launch))
        #expect(controller.automaticChecks)
    }

    @Test func noAutomaticCheckBeforeAWeekFromTheFirstLaunch() async {
        let fetcher = FakeFetcher(.success(Self.release("0.5")))
        let clock = Clock(launch)
        let (controller, defaults) = makeController(fetcher: fetcher, clock: clock)
        await controller.runAutomaticCheckIfDue()
        clock.now = launch + 6 * day
        // A later launch reads the stored first-launch date.
        let (relaunched, _) = makeController(fetcher: fetcher, clock: clock, defaults: defaults)
        await relaunched.runAutomaticCheckIfDue()
        #expect(fetcher.requests == 0)
        #expect(controller.knownUpdate == nil)
    }

    @Test func checksOnceAWeekAtLaunchOrWake() async {
        let fetcher = FakeFetcher(.success(Self.release("0.4.1")))
        let clock = Clock(launch)
        let (controller, _) = makeController(fetcher: fetcher, clock: clock)
        clock.now = launch + 7 * day
        await controller.runAutomaticCheckIfDue()
        #expect(fetcher.requests == 1)
        #expect(controller.lastCheck == clock.now)
        clock.now += 3 * day
        await controller.runAutomaticCheckIfDue()
        #expect(fetcher.requests == 1)
        clock.now += 4 * day
        await controller.runAutomaticCheckIfDue()
        #expect(fetcher.requests == 2)
    }

    @Test func turnedOffMeansNoRequest() async {
        let fetcher = FakeFetcher(.success(Self.release("0.5")))
        let clock = Clock(launch)
        let (controller, defaults) = makeController(fetcher: fetcher, clock: clock)
        controller.automaticChecks = false
        clock.now = launch + 30 * day
        await controller.runAutomaticCheckIfDue()
        controller.scheduleAutomaticCheck()
        #expect(fetcher.requests == 0)
        let (relaunched, _) = makeController(fetcher: fetcher, clock: clock, defaults: defaults)
        #expect(!relaunched.automaticChecks)
        #expect(!relaunched.isAutomaticCheckDue)
    }

    @Test func aFailedAutomaticCheckStaysQuietAndRetriesNextTime() async {
        let fetcher = FakeFetcher(.failure(.offline))
        let clock = Clock(launch)
        let (controller, _) = makeController(fetcher: fetcher, clock: clock)
        clock.now = launch + 8 * day
        await controller.check(manual: false)
        #expect(controller.activity == .idle)
        #expect(controller.lastCheck == nil)
        #expect(controller.isAutomaticCheckDue)
    }

    @Test func aFailedManualCheckSaysWhy() async {
        let (controller, _) = makeController(fetcher: FakeFetcher(.failure(.httpStatus(403))), clock: Clock(launch))
        await controller.check(manual: true)
        #expect(controller.activity == .checkFailed(UpdateCheckError.httpStatus(403).reason))
    }

    @Test func aNewerReleaseIsKeptAndShownInTheMenu() async {
        let fetcher = FakeFetcher(.success(Self.release("0.5")))
        let clock = Clock(launch)
        let (controller, defaults) = makeController(fetcher: fetcher, clock: clock)
        await controller.check(manual: true)
        #expect(controller.knownUpdate == Self.release("0.5"))
        #expect(controller.menuUpdate?.version == AppVersion("0.5"))
        // Still known at the next launch, until installed, skipped or superseded.
        let (relaunched, _) = makeController(fetcher: fetcher, clock: clock, defaults: defaults)
        #expect(relaunched.knownUpdate == Self.release("0.5"))
        fetcher.answer(.success(Self.release("0.5.1")))
        await relaunched.check(manual: false)
        #expect(relaunched.knownUpdate?.version == AppVersion("0.5.1"))
    }

    @Test func theSameOrAnOlderReleaseIsNoUpdate() async {
        let fetcher = FakeFetcher(.success(Self.release("0.4.1")))
        let (controller, _) = makeController(fetcher: fetcher, clock: Clock(launch))
        await controller.check(manual: true)
        #expect(controller.knownUpdate == nil)
        #expect(controller.isUpToDate)
        #expect(controller.menuUpdate == nil)
    }

    @Test func anUpdateInstalledSinceIsForgottenAtLaunch() async {
        let fetcher = FakeFetcher(.success(Self.release("0.5")))
        let clock = Clock(launch)
        let (controller, defaults) = makeController(fetcher: fetcher, clock: clock)
        await controller.check(manual: true)
        let (updated, _) = makeController(fetcher: fetcher, clock: clock, defaults: defaults, current: "0.5")
        #expect(updated.knownUpdate == nil)
    }

    @Test func skipHidesTheVersionFromAutomaticChecksOnly() async {
        let fetcher = FakeFetcher(.success(Self.release("0.5")))
        let clock = Clock(launch)
        let (controller, _) = makeController(fetcher: fetcher, clock: clock)
        await controller.check(manual: true)
        controller.skipKnownUpdate()
        #expect(controller.knownUpdate == nil)
        #expect(controller.menuUpdate == nil)

        clock.now += 8 * day
        await controller.runAutomaticCheckIfDue()
        #expect(fetcher.requests == 2)
        #expect(controller.knownUpdate == nil)

        // The button shows it again, in Settings only: the menu still leaves a skipped version out.
        await controller.check(manual: true)
        #expect(controller.knownUpdate?.version == AppVersion("0.5"))
        #expect(controller.menuUpdate == nil)

        // A newer release than the skipped one is offered everywhere.
        fetcher.answer(.success(Self.release("0.6")))
        clock.now += 8 * day
        await controller.runAutomaticCheckIfDue()
        #expect(controller.menuUpdate?.version == AppVersion("0.6"))
    }

    @Test func theMenuItemNamesTheVersion() {
        #expect(StatusMenuController.updateTitle(AppVersion("0.5")!) == "Update to TransPop 0.5…")
    }
}

struct UpdateVerifierTests {
    nonisolated private static let installedRelease = URL(fileURLWithPath: "/Applications/TransPop.app")
    /// A release build signed with "TransPop Signing" is on this Mac (the maintainer's).
    nonisolated private static let hasSignedRelease: Bool = (try? UpdateVerifier.checkSignature(of: installedRelease)) != nil

    @Test func requirementMatchesTheReleaseScript() throws {
        let script = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "scripts/make-dmg.sh")
        let text = try String(contentsOf: script, encoding: .utf8)
        let line = try #require(text.split(separator: "\n").first { $0.hasPrefix("CERTIFICATE_SHA1=") })
        let hash = line.split(separator: "\"")[1].lowercased()
        #expect(UpdateVerifier.requirement == #"identifier "local.transpop.TransPop" and certificate leaf = H"\#(hash)""#)
    }

    @Test func checksIdentifierAndVersion() throws {
        let current = AppVersion("0.4.1")!
        let next = AppVersion("0.5")!
        let good: [String: Any] = ["CFBundleIdentifier": "local.transpop.TransPop", "CFBundleShortVersionString": "0.5"]
        try UpdateVerifier.checkBundle(info: good, expectedVersion: next, currentVersion: current)

        var wrongApp = good
        wrongApp["CFBundleIdentifier"] = "local.other.App"
        #expect(throws: UpdateInstallError.wrongApp) {
            try UpdateVerifier.checkBundle(info: wrongApp, expectedVersion: next, currentVersion: current)
        }
        #expect(throws: UpdateInstallError.wrongVersion) {
            try UpdateVerifier.checkBundle(info: good, expectedVersion: AppVersion("0.6")!, currentVersion: current)
        }
        #expect(throws: UpdateInstallError.notNewer) {
            try UpdateVerifier.checkBundle(info: good, expectedVersion: next, currentVersion: next)
        }
        #expect(throws: UpdateInstallError.notNewer) {
            try UpdateVerifier.checkBundle(info: good, expectedVersion: next, currentVersion: AppVersion("0.5.1")!)
        }
    }

    @Test func refusesAnAdHocSignedApp() throws {
        let app = try Self.makeAdHocApp()
        defer { try? FileManager.default.removeItem(at: app.deletingLastPathComponent()) }
        #expect(throws: UpdateInstallError.badSignature) { try UpdateVerifier.checkSignature(of: app) }
    }

    @Test func refusesAnAppSignedWithAnotherCertificate() {
        #expect(throws: UpdateInstallError.badSignature) {
            try UpdateVerifier.checkSignature(of: URL(fileURLWithPath: "/System/Applications/Calculator.app"))
        }
    }

    @Test(.enabled(if: hasSignedRelease, "needs a release build in /Applications"))
    func acceptsTheReleaseAndRefusesItOnceTampered() throws {
        try UpdateVerifier.checkSignature(of: Self.installedRelease)
        let folder = FileManager.default.temporaryDirectory.appending(path: "TransPopTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let copy = folder.appending(path: "TransPop.app")
        try Self.run("/usr/bin/ditto", [Self.installedRelease.path, copy.path])
        try UpdateVerifier.checkSignature(of: copy)

        let icon = copy.appending(path: "Contents/Resources/AppIcon.icns")
        var data = try Data(contentsOf: icon)
        data[data.count / 2] ^= 0xFF
        try data.write(to: icon)
        #expect(throws: UpdateInstallError.badSignature) { try UpdateVerifier.checkSignature(of: copy) }
    }

    /// A tiny app with TransPop's bundle ID, signed ad hoc.
    private static func makeAdHocApp() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(path: "TransPopTests-\(UUID().uuidString)")
        let app = folder.appending(path: "TransPop.app")
        let macOS = app.appending(path: "Contents/MacOS")
        try FileManager.default.createDirectory(at: macOS, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: URL(fileURLWithPath: "/usr/bin/true"), to: macOS.appending(path: "TransPop"))
        let info: [String: Any] = ["CFBundleIdentifier": "local.transpop.TransPop", "CFBundleExecutable": "TransPop",
                                   "CFBundleShortVersionString": "9.9", "CFBundlePackageType": "APPL"]
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            .write(to: app.appending(path: "Contents/Info.plist"))
        try run("/usr/bin/codesign", ["--force", "--sign", "-", app.path])
        return app
    }

    private static func run(_ tool: String, _ arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        #expect(process.terminationStatus == 0, "\(tool) \(arguments)")
    }
}

struct InstallAvailabilityTests {
    @Test func debugBuildsNeverInstall() {
        #expect(InstallAvailability.of(bundleURL: URL(fileURLWithPath: NSTemporaryDirectory()), isDebugBuild: true) == .debugBuild)
    }

    @Test func aTranslocatedAppCantReplaceItself() {
        let url = URL(fileURLWithPath: "/private/var/folders/xy/abc/T/AppTranslocation/1234/d/TransPop.app")
        #expect(InstallAvailability.of(bundleURL: url, isDebugBuild: false) == .translocated)
    }

    @Test func aReadOnlyFolderFallsBackToDownload() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "TransPopTests-\(UUID().uuidString)")
        let app = folder.appending(path: "TransPop.app")
        try FileManager.default.createDirectory(at: app, withIntermediateDirectories: true)
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path)
            try? FileManager.default.removeItem(at: folder)
        }
        #expect(InstallAvailability.of(bundleURL: app, isDebugBuild: false) == .available)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder.path)
        #expect(InstallAvailability.of(bundleURL: app, isDebugBuild: false) == .notWritable)
    }
}
