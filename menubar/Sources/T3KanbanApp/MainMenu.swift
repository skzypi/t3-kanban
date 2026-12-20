import AppKit

/// A menu bar-only app has no visible menu, but key equivalents still go through `NSApp.mainMenu`.
/// This gives the board window the usual shortcuts. No Cmd-Q on purpose: it would quit the
/// whole app (icon included) when someone only wants to close the window.
@MainActor
enum MainMenu {
    static func install() {
        let main = NSMenu()
        main.addItem(submenu("T3 Kanban", []))
        main.addItem(submenu("Edycja", [
            item("Kopiuj", #selector(NSText.copy(_:)), "c"),
            item("Wklej", #selector(NSText.paste(_:)), "v"),
            item("Zaznacz wszystko", #selector(NSText.selectAll(_:)), "a"),
        ]))
        main.addItem(submenu("Okno", [
            item("Odśwież", Selector(("reload:")), "r"),
            item("Minimalizuj", #selector(NSWindow.performMiniaturize(_:)), "m"),
            item("Zamknij", #selector(NSWindow.performClose(_:)), "w"),
        ]))
        NSApp.mainMenu = main
    }

    private static func item(_ title: String, _ action: Selector, _ key: String) -> NSMenuItem {
        NSMenuItem(title: title, action: action, keyEquivalent: key)
    }

    private static func submenu(_ title: String, _ items: [NSMenuItem]) -> NSMenuItem {
        let parent = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        let menu = NSMenu(title: title)
        items.forEach(menu.addItem)
        parent.submenu = menu
        return parent
    }
}
