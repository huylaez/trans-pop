import AppKit

/// Runs a copy action and reads the copied text, then puts the user's clipboard back when it is safe to do so.
final class PasteboardGuard {
    /// Marker that tells clipboard managers to ignore this write.
    static let transientType = NSPasteboard.PasteboardType("org.nspasteboard.TransientType")

    private let pasteboard: NSPasteboard
    private let pollInterval: Duration

    init(pasteboard: NSPasteboard = .general, pollInterval: Duration = .milliseconds(5)) {
        self.pasteboard = pasteboard
        self.pollInterval = pollInterval
    }

    /// - Parameters:
    ///   - timeout: How long to wait for the clipboard to change after `action`.
    ///   - action: Triggers the copy in the other app (menu press or ⌘C).
    /// - Returns: The copied text, or nil when nothing new was copied.
    func copiedText(timeout: Duration, action: () throws -> Void) async -> String? {
        let backup = snapshot()
        // Baseline taken right before the action, so earlier writes by others are not mistaken for our result.
        let baseline = pasteboard.changeCount
        var acceptedChangeCount: Int?
        var result: String?

        do {
            try action()
        } catch {
            return nil
        }

        let clock = ContinuousClock()
        let deadline = clock.now + timeout
        while clock.now < deadline {
            if pasteboard.changeCount != baseline,
               let text = pasteboard.string(forType: .string), !text.isEmpty {
                result = text
                acceptedChangeCount = pasteboard.changeCount
                break
            }
            try? await Task.sleep(for: pollInterval)
        }

        if shouldRestore(baseline: baseline, acceptedChangeCount: acceptedChangeCount) {
            restore(backup)
        }
        return result
    }

    /// Restore only when it cannot overwrite something another app wrote in the meantime.
    private func shouldRestore(baseline: Int, acceptedChangeCount: Int?) -> Bool {
        let current = pasteboard.changeCount
        // Our copy is still the latest write.
        if let acceptedChangeCount, current == acceptedChangeCount {
            return true
        }
        // The app copied an empty selection and wiped the clipboard.
        if current != baseline, isEffectivelyEmpty {
            return true
        }
        // Unchanged, or another app wrote something meaningful (e.g. a screenshot tool): leave it.
        return false
    }

    private var isEffectivelyEmpty: Bool {
        guard let items = pasteboard.pasteboardItems, !items.isEmpty else { return true }
        let types = Set(items.flatMap(\.types))
        if types.isEmpty { return true }
        if types == [.string] {
            return (pasteboard.string(forType: .string) ?? "").isEmpty
        }
        return false
    }

    // MARK: - Snapshot

    private typealias Snapshot = [[NSPasteboard.PasteboardType: Data]]

    private func snapshot() -> Snapshot {
        (pasteboard.pasteboardItems ?? []).map { item in
            var entry: [NSPasteboard.PasteboardType: Data] = [:]
            for type in item.types {
                if let data = item.data(forType: type) {
                    entry[type] = data
                }
            }
            return entry
        }
    }

    private func restore(_ snapshot: Snapshot) {
        pasteboard.clearContents()
        let items: [NSPasteboardItem] = snapshot.compactMap { entry in
            guard !entry.isEmpty else { return nil }
            let item = NSPasteboardItem()
            for (type, data) in entry {
                item.setData(data, forType: type)
            }
            item.setData(Data(), forType: Self.transientType)
            return item
        }
        if !items.isEmpty {
            pasteboard.writeObjects(items)
        }
    }
}
