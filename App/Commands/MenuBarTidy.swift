import AppKit

/// Screen 71's menu bar over what SwiftUI and AppKit build (A64, A68): Palette before View, and no system item that
/// repeats one of Koppsa's (Close, Enter full screen) or another system item (Show tab bar).
///
/// SwiftUI puts a CommandMenu after View, and AppKit adds its own Enter Full Screen, Close and tab items as windows
/// come and go; the menu bar is tidied after every such addition. Edit and Window stay (macOS: text editing keys and
/// the window list live there).
@MainActor enum MenuBarTidy {
    /// The actions of the system's own items that may repeat Koppsa's or each other.
    static let systemActions: Set<String> = ["toggleFullScreen:", "performClose:", "toggleTabBar:",
                                             "toggleTabOverview:"]

    /// Tidies a menu bar; returns whether anything changed.
    @discardableResult static func tidy(_ bar: NSMenu) -> Bool {
        let moved = reorder(bar)
        let removed = removeDuplicates(bar)
        return moved || removed
    }

    /// A64: Palette goes right before View.
    @discardableResult static func reorder(_ bar: NSMenu) -> Bool {
        guard let palette = bar.items.first(where: { $0.submenu != nil && $0.title == "Palette" }),
              let view = bar.items.first(where: { $0.submenu != nil && $0.title == "View" }) else { return false }
        let p = bar.index(of: palette), v = bar.index(of: view)
        guard p > v else { return false }
        bar.removeItem(palette)
        bar.insertItem(palette, at: bar.index(of: view))
        return true
    }

    /// A title as compared: case, an ellipsis and Enter or Exit set aside ("Enter Full Screen" is "full screen").
    static func key(_ title: String) -> String {
        var t = title.lowercased().trimmingCharacters(in: .whitespaces)
        for suffix in ["…", "..."] where t.hasSuffix(suffix) { t = String(t.dropLast(suffix.count)) }
        for prefix in ["enter ", "exit "] where t.hasPrefix(prefix) && t.hasSuffix("full screen") {
            t = String(t.dropFirst(prefix.count))
        }
        return t
    }

    static func isSystem(_ item: NSMenuItem) -> Bool {
        item.action.map { systemActions.contains(NSStringFromSelector($0)) } ?? false
    }

    /// A68: removes a system item whose title Koppsa's own items already have, or that an earlier system item has.
    @discardableResult static func removeDuplicates(_ bar: NSMenu) -> Bool {
        let all = bar.items.compactMap(\.submenu).flatMap { menu in menu.items.map { (menu, $0) } }
        let koppsa = Set(all.filter { !$0.1.isSeparatorItem && !isSystem($0.1) }.map { key($0.1.title) })
        var seen = Set<String>()
        var changed: Set<ObjectIdentifier> = []
        var menus: [NSMenu] = []
        for (menu, item) in all where isSystem(item) {
            let k = key(item.title)
            if koppsa.contains(k) || seen.contains(k) {
                menu.removeItem(item)
                if changed.insert(ObjectIdentifier(menu)).inserted { menus.append(menu) }
            } else {
                seen.insert(k)
            }
        }
        menus.forEach(tidySeparators)
        return !menus.isEmpty
    }

    /// No separator first, last or next to another.
    static func tidySeparators(_ menu: NSMenu) {
        var previousWasSeparator = true
        for item in menu.items {
            if item.isSeparatorItem, previousWasSeparator { menu.removeItem(item); continue }
            previousWasSeparator = item.isSeparatorItem
        }
        while let last = menu.items.last, last.isSeparatorItem { menu.removeItem(last) }
    }

    // MARK: Live

    private static var observer: NSObjectProtocol?
    private static var scheduled = false

    /// Tidies the app's menu bar now and after every item added to any menu (coalesced to one pass).
    static func install() {
        if let bar = NSApp?.mainMenu { tidy(bar) }
        guard observer == nil else { return }
        observer = NotificationCenter.default.addObserver(forName: NSMenu.didAddItemNotification, object: nil,
                                                          queue: .main) { _ in
            MainActor.assumeIsolated { schedule() }
        }
    }

    private static func schedule() {
        guard !scheduled else { return }
        scheduled = true
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                scheduled = false
                if let bar = NSApp?.mainMenu { tidy(bar) }
            }
        }
    }
}
