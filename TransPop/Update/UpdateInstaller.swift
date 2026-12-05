import AppKit
import Foundation

/// Whether Update Now can replace the running app; otherwise Settings offers Download ↗ instead.
nonisolated enum InstallAvailability: Equatable, Sendable {
    case available
    /// Opened from the disk image or Downloads with quarantine: macOS runs a read-only copy.
    case translocated
    /// The user can't write the app or its folder (e.g. installed by another admin account).
    case notWritable
    /// Debug builds are signed by the developer, not with the release certificate.
    case debugBuild

    static func of(bundleURL: URL, isDebugBuild: Bool, fileManager: FileManager = .default) -> InstallAvailability {
        if isDebugBuild { return .debugBuild }
        if bundleURL.path.contains("/AppTranslocation/") { return .translocated }
        guard fileManager.isWritableFile(atPath: bundleURL.path),
              fileManager.isWritableFile(atPath: bundleURL.deletingLastPathComponent().path) else {
            return .notWritable
        }
        return .available
    }

    static var forRunningApp: InstallAvailability {
        #if DEBUG
        of(bundleURL: Bundle.main.bundleURL, isDebugBuild: true)
        #else
        of(bundleURL: Bundle.main.bundleURL, isDebugBuild: false)
        #endif
    }

    /// Shown next to Download ↗ when Update Now isn't offered.
    var note: String? {
        switch self {
        case .available: nil
        case .translocated: "Move TransPop to Applications to update it from here."
        case .notWritable: "TransPop can't replace itself in its folder; download the update instead."
        case .debugBuild: "Debug builds don't install updates."
        }
    }
}

/// The steps of Update Now: download, copy out of the disk image, replace, relaunch. Verification is
/// `UpdateVerifier`, run between the copy and the replace.
nonisolated enum UpdateInstaller {
    /// Downloads and staging copies live here; removed after every attempt and at launch.
    static var workFolder: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appending(path: "local.transpop.TransPop/Updates", directoryHint: .isDirectory)
    }

    /// Downloads the release's disk image into a fresh folder and checks its size.
    static func download(_ release: Release, progress: @escaping @Sendable (Int64, Int64) -> Void) async throws -> URL {
        let folder = workFolder.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let destination = folder.appending(path: Release.diskImageName)
        let file = try await DiskImageDownload.run(release.diskImageURL, to: destination, progress: progress)
        let size = (try? FileManager.default.attributesOfItem(atPath: file.path)[.size] as? NSNumber)?.int64Value
        guard size == release.diskImageSize else { throw UpdateInstallError.sizeMismatch }
        return file
    }

    /// Mounts the disk image read-only and hidden, and copies `TransPop.app` into a replacement folder
    /// on the same volume as `target` (so the replace is an atomic swap). Returns the copy.
    @concurrent
    static func stage(diskImage: URL, replacing target: URL) async throws -> URL {
        let mountParent = FileManager.default.temporaryDirectory
        let output: Data
        do {
            output = try run("/usr/bin/hdiutil", ["attach", "-nobrowse", "-readonly", "-noautoopen",
                                                  "-mountrandom", mountParent.path, "-plist", diskImage.path])
        } catch {
            throw UpdateInstallError.diskImage
        }
        guard let plist = try? PropertyListSerialization.propertyList(from: output, format: nil) as? [String: Any],
              let entities = plist["system-entities"] as? [[String: Any]],
              let mountPath = entities.compactMap({ $0["mount-point"] as? String }).first else {
            throw UpdateInstallError.diskImage
        }
        defer { _ = try? run("/usr/bin/hdiutil", ["detach", mountPath, "-force", "-quiet"]) }

        let app = URL(fileURLWithPath: mountPath).appending(path: "TransPop.app", directoryHint: .isDirectory)
        guard FileManager.default.fileExists(atPath: app.path) else { throw UpdateInstallError.diskImage }
        do {
            let folder = try FileManager.default.url(for: .itemReplacementDirectory, in: .userDomainMask,
                                                     appropriateFor: target, create: true)
            let copy = folder.appending(path: "TransPop.app", directoryHint: .isDirectory)
            _ = try run("/usr/bin/ditto", [app.path, copy.path])
            return copy
        } catch {
            throw UpdateInstallError.copy
        }
    }

    /// Swaps the verified copy in place of `target`. Returns the installed app's URL.
    static func replace(_ target: URL, with staged: URL) throws -> URL {
        do {
            let installed = try FileManager.default.replaceItemAt(target, withItemAt: staged, backupItemName: nil,
                                                                  options: [.usingNewMetadataOnly]) ?? target
            try? FileManager.default.removeItem(at: staged.deletingLastPathComponent())
            return installed
        } catch {
            throw UpdateInstallError.replace(error.localizedDescription)
        }
    }

    /// Removes a staged copy's replacement folder (after a failure or cancel).
    static func discard(staged: URL) {
        try? FileManager.default.removeItem(at: staged.deletingLastPathComponent())
    }

    static func cleanUp() {
        try? FileManager.default.removeItem(at: workFolder)
    }

    /// Opens `app` once this process has quit (so hotkeys and the menu bar item are never registered
    /// twice), then quits.
    @MainActor
    static func relaunch(_ app: URL) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", #"while /bin/kill -0 "$0" 2>/dev/null; do /bin/sleep 0.2; done; /usr/bin/open "$1""#,
                             String(ProcessInfo.processInfo.processIdentifier), app.path]
        do {
            try process.run()
        } catch {
            NSWorkspace.shared.open(app)
        }
        NSApp.terminate(nil)
    }

    /// Runs a tool that ships with macOS and returns its standard output; throws on a non-zero exit.
    private static func run(_ tool: String, _ arguments: [String]) throws -> Data {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        try process.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw UpdateInstallError.download("\(tool) exited with \(process.terminationStatus)")
        }
        return data
    }
}

/// One download with progress, cancellable through the calling task.
private nonisolated final class DiskImageDownload: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let destination: URL
    private let progress: @Sendable (Int64, Int64) -> Void
    private let lock = NSLock()
    private var continuation: CheckedContinuation<URL, Error>?
    private var result: Result<URL, Error>?

    private init(destination: URL, progress: @escaping @Sendable (Int64, Int64) -> Void) {
        self.destination = destination
        self.progress = progress
    }

    static func run(_ url: URL, to destination: URL, progress: @escaping @Sendable (Int64, Int64) -> Void) async throws -> URL {
        let download = DiskImageDownload(destination: destination, progress: progress)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 30
        let session = URLSession(configuration: configuration, delegate: download, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        var request = URLRequest(url: url)
        request.setValue(GitHubReleaseFetcher.userAgent, forHTTPHeaderField: "User-Agent")
        let task = session.downloadTask(with: request)
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                download.lock.withLock { download.continuation = continuation }
                task.resume()
            }
        } onCancel: {
            task.cancel()
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
                    totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        progress(totalBytesWritten, totalBytesExpectedToWrite)
    }

    /// The file must be moved before this returns; URLSession deletes it afterwards.
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        let outcome: Result<URL, Error>
        if let http = downloadTask.response as? HTTPURLResponse, http.statusCode != 200 {
            outcome = .failure(UpdateInstallError.download("HTTP \(http.statusCode)"))
        } else {
            do {
                try? FileManager.default.removeItem(at: destination)
                try FileManager.default.moveItem(at: location, to: destination)
                outcome = .success(destination)
            } catch {
                outcome = .failure(UpdateInstallError.download(error.localizedDescription))
            }
        }
        lock.withLock { result = outcome }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        let continuation = lock.withLock { () -> CheckedContinuation<URL, Error>? in
            defer { self.continuation = nil }
            return self.continuation
        }
        if let error {
            if (error as? URLError)?.code == .cancelled {
                continuation?.resume(throwing: CancellationError())
            } else {
                continuation?.resume(throwing: UpdateInstallError.download(error.localizedDescription))
            }
        } else {
            let outcome = lock.withLock { result } ?? .failure(UpdateInstallError.download("no file"))
            continuation?.resume(with: outcome)
        }
    }
}
