import ApplicationServices
import OSLog

/// Finds and presses the frontmost app's own "Copy" menu item through Accessibility.
///
/// Pressing the menu item avoids the held-modifier problem of a synthesized ⌘C:
/// while the user still holds the hotkey's modifiers, a fake ⌘C can arrive as ⌥⌘C,
/// which some apps bind to other commands.
struct MenuCopyAction {
    enum Lookup {
        /// An enabled Copy item.
        case found(AXUIElement)
        /// The item exists but is disabled: nothing is selected.
        case disabled
        /// The app has no recognizable Copy item.
        case notFound
    }

    /// Edit is usually the 4th menu bar item (Apple, App, File, Edit).
    private static let preferredMenuIndex = 3
    private static let copySelector = "copy:"

    private let logger = Logger(subsystem: "local.transpop.TransPop", category: "textgrab")

    func lookup(in appElement: AXUIElement) -> Lookup {
        guard let menuBar = try? appElement.element(kAXMenuBarAttribute) else {
            return .notFound
        }
        let topItems = (try? menuBar.elements(kAXChildrenAttribute)) ?? []
        guard !topItems.isEmpty else { return .notFound }

        for index in Self.searchOrder(count: topItems.count) {
            if let item = copyItem(under: topItems[index]) {
                let enabled = (try? item.bool(kAXEnabledAttribute)) ?? true
                logger.debug("Copy item found in menu \(index), enabled: \(enabled)")
                return enabled ? .found(item) : .disabled
            }
        }
        return .notFound
    }

    func press(_ item: AXUIElement) throws {
        try item.perform(kAXPressAction)
    }

    /// Indices to check: the preferred index first, then its neighbors alternating left and right.
    static func searchOrder(count: Int) -> [Int] {
        guard count > 0 else { return [] }
        let start = min(preferredMenuIndex, count - 1)
        var order = [start]
        var offset = 1
        while order.count < count {
            if start - offset >= 0 { order.append(start - offset) }
            if start + offset < count { order.append(start + offset) }
            offset += 1
        }
        return order
    }

    /// Looks only at the direct items of a top-level menu, not at nested submenus.
    private func copyItem(under menuBarItem: AXUIElement) -> AXUIElement? {
        let menus = (try? menuBarItem.elements(kAXChildrenAttribute)) ?? []
        var shortcutMatch: AXUIElement?
        for menu in menus {
            let items = (try? menu.elements(kAXChildrenAttribute)) ?? []
            for item in items {
                // The action selector is locale-independent and the most reliable signal.
                if (try? item.string("AXIdentifier")) == Self.copySelector {
                    return item
                }
                if shortcutMatch == nil, isPlainCommandC(item) {
                    shortcutMatch = item
                }
            }
        }
        return shortcutMatch
    }

    /// True when the item's shortcut is exactly ⌘C.
    private func isPlainCommandC(_ item: AXUIElement) -> Bool {
        guard let character = try? item.string(kAXMenuItemCmdCharAttribute),
              character.uppercased() == "C" else { return false }
        // kAXMenuItemModifierNone (0) means ⌘ alone.
        let modifiers = (try? item.int(kAXMenuItemCmdModifiersAttribute)) ?? 0
        return modifiers == 0
    }
}
