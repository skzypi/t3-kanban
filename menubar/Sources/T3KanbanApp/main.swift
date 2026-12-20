import AppKit

// Menu bar only (no Dock icon): LSUIElement in Info.plist, .accessory when run unbundled.
// The board window switches to .regular while it is open (Dock icon, Cmd-Tab).
MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.run()
}
