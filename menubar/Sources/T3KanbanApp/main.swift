import AppKit

// Menu bar only (no Dock icon): LSUIElement in Info.plist, .accessory when run unbundled.
MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.run()
}
