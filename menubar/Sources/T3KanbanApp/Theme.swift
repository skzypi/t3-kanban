import AppKit
import CoreText

/// Board colours (public/style.css) and the Jost font for the native parts of the popover.
@MainActor
enum Theme {
    static let bg = NSColor(srgbRed: 0x0d / 255, green: 0x0d / 255, blue: 0x0f / 255, alpha: 1)
    static let line = NSColor(srgbRed: 0x2a / 255, green: 0x2a / 255, blue: 0x30 / 255, alpha: 1)
    static let text = NSColor(srgbRed: 0xec / 255, green: 0xec / 255, blue: 0xf1 / 255, alpha: 1)
    static let muted = NSColor(srgbRed: 0x8b / 255, green: 0x8b / 255, blue: 0x96 / 255, alpha: 1)
    /// Unavailable controls: dimmer than `muted`, still readable (3.7:1 on `bg`).
    static let disabled = NSColor(srgbRed: 0x6c / 255, green: 0x6c / 255, blue: 0x76 / 255, alpha: 1)
    static let red = NSColor(srgbRed: 0xff / 255, green: 0x3b / 255, blue: 0x3b / 255, alpha: 1)

    private static var registered = false

    /// Registers the bundled Jost (Contents/Resources, or menubar/Resources under `swift run`).
    static func registerFont() {
        guard !registered else { return }
        registered = true
        let dev = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../../Resources/Jost.ttf").standardized
        let url = Bundle.main.url(forResource: "Jost", withExtension: "ttf") ?? dev
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
    }

    static func font(_ size: CGFloat, _ weight: NSFont.Weight) -> NSFont {
        registerFont()
        let descriptor = NSFontDescriptor(fontAttributes: [.family: "Jost", .traits: [NSFontDescriptor.TraitKey.weight: weight]])
        if let font = NSFont(descriptor: descriptor, size: size), font.familyName == "Jost" { return font }
        return NSFont.systemFont(ofSize: size, weight: weight)
    }

    /// Small uppercase, letter-spaced label text.
    static func caps(_ string: String, size: CGFloat = 11, weight: NSFont.Weight = .medium, color: NSColor, kern: CGFloat = 1.2) -> NSAttributedString {
        NSAttributedString(string: string.uppercased(), attributes: [.font: font(size, weight), .foregroundColor: color, .kern: kern])
    }
}

/// AppKit dims a disabled button's title once more, on top of `Theme.disabled`; draw it as given instead.
final class PlainTitleCell: NSButtonCell {
    override func drawTitle(_ title: NSAttributedString, withFrame frame: NSRect, in controlView: NSView) -> NSRect {
        guard !isEnabled else { return super.drawTitle(title, withFrame: frame, in: controlView) }
        attributedTitle.draw(in: frame) // `title` arrives already dimmed
        return frame
    }
}

/// Flat text button: muted caps (or `restColor`), brightens on hover; optional red outline.
@MainActor
final class FlatButton: NSButton {
    override class var cellClass: AnyClass? { get { PlainTitleCell.self } set {} }

    private let label: String
    private let hoverColor: NSColor
    private let restColor: NSColor
    private let outlined: Bool
    private var hovering = false { didSet { refresh() } }

    init(_ label: String, hoverColor: NSColor = Theme.text, restColor: NSColor = Theme.muted, outlined: Bool = false,
         target: AnyObject?, action: Selector) {
        self.label = label
        self.hoverColor = hoverColor
        self.restColor = restColor
        self.outlined = outlined
        super.init(frame: .zero)
        self.target = target
        self.action = action
        isBordered = false
        wantsLayer = true
        if outlined {
            layer?.borderWidth = 1
            layer?.borderColor = Theme.red.cgColor
        }
        refresh()
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override var intrinsicContentSize: NSSize {
        let s = attributedTitle.size()
        return NSSize(width: ceil(s.width) + (outlined ? 32 : 12), height: outlined ? 32 : 26)
    }

    override var isEnabled: Bool { didSet { refresh() } }

    private func refresh() {
        let color = !isEnabled ? Theme.disabled : (hovering || outlined ? hoverColor : restColor)
        attributedTitle = Theme.caps(label, color: color)
        layer?.backgroundColor = (outlined && hovering) ? Theme.red.withAlphaComponent(0.15).cgColor : nil
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }

    override func mouseEntered(with event: NSEvent) { hovering = true }
    override func mouseExited(with event: NSEvent) { hovering = false }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }
}

/// Borderless SF Symbol button (the footer gear): muted, brightens on hover, red while `isActive`.
@MainActor
final class SymbolButton: NSButton {
    var isActive = false { didSet { refresh() } }
    private var hovering = false { didSet { refresh() } }

    init(symbol: String, label: String, target: AnyObject?, action: Selector) {
        super.init(frame: .zero)
        self.target = target
        self.action = action
        isBordered = false
        imagePosition = .imageOnly
        image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)?
            .withSymbolConfiguration(.init(pointSize: 13, weight: .regular))
        toolTip = label
        setAccessibilityLabel(label)
        refresh()
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override var intrinsicContentSize: NSSize { NSSize(width: 30, height: 26) }

    private func refresh() { contentTintColor = isActive ? Theme.red : (hovering ? Theme.text : Theme.muted) }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }

    override func mouseEntered(with event: NSEvent) { hovering = true }
    override func mouseExited(with event: NSEvent) { hovering = false }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }
}
