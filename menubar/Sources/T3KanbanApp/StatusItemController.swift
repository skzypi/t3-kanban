import AppKit
import KanbanCore

/// The menu bar icon: grey board glyph, red "to answer" and yellow "to react" counters, "!" when T3 data cannot be read.
@MainActor
final class StatusItemController: NSObject {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    var onClick: (NSStatusBarButton) -> Void = { _ in }
    /// What the icon shows next to the glyph (settings); applied at once.
    var style: IconStyle = .both { didSet { update(state) } }
    private var state: IconState = .idle
    /// The icon's button, to show the popover from elsewhere (a notification click).
    var button: NSStatusBarButton? { item.button }

    /// Yellow on a dark menu bar, dark amber on a light one (yellow on white is about 1.5:1).
    private static let reactColor = NSColor(name: nil) { appearance in
        switch appearance.bestMatch(from: [.aqua, .darkAqua, .vibrantLight, .vibrantDark]) {
        case .darkAqua, .vibrantDark: return .systemYellow
        default: return NSColor(srgbRed: 0x8f / 255, green: 0x5a / 255, blue: 0, alpha: 1)
        }
    }

    override init() {
        super.init()
        item.button?.target = self
        item.button?.action = #selector(clicked)
        item.button?.imagePosition = .imageLeading
        update(.idle)
    }

    @objc private func clicked() {
        if let button = item.button { onClick(button) }
    }

    func update(_ state: IconState) {
        self.state = state
        guard let button = item.button else { return }
        switch state {
        case .offline:
            button.image = Self.symbol("exclamationmark.triangle", "T3 Kanban: nie mogę odczytać danych T3")
            button.attributedTitle = NSAttributedString(string: "")
            button.toolTip = "T3 Kanban: nie mogę odczytać danych T3 (szczegóły po kliknięciu)"
        case .idle:
            button.image = Self.symbol("rectangle.split.3x1", "T3 Kanban")
            button.attributedTitle = NSAttributedString(string: "")
            button.toolTip = "T3 Kanban: nic nie czeka"
        case let .counts(answer, react):
            button.image = Self.symbol("rectangle.split.3x1", "T3 Kanban")
            button.attributedTitle = Self.title(IconBadge.of(state, style: style))
            button.toolTip = "T3 Kanban: \(answer) do odpowiedzi, \(react) do reakcji"
        }
    }

    private static func symbol(_ name: String, _ label: String) -> NSImage? {
        let image = NSImage(systemSymbolName: name, accessibilityDescription: label)
        image?.isTemplate = true
        return image
    }

    private static func title(_ badge: IconBadge) -> NSAttributedString {
        let font = NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .semibold)
        switch badge {
        case .none:
            return NSAttributedString(string: "")
        case let .dot(answer):
            let dot = NSFont.systemFont(ofSize: 9)
            return NSAttributedString(string: " ●", attributes: [.font: dot, .baselineOffset: 1,
                                                                 .foregroundColor: answer ? NSColor.systemRed : Self.reactColor])
        case let .counters(answer, react):
            let out = NSMutableAttributedString()
            for (value, color) in [(answer, NSColor.systemRed), (react, Self.reactColor)] {
                guard let value else { continue }
                out.append(NSAttributedString(string: " \(value)", attributes: [.font: font, .foregroundColor: color]))
            }
            return out
        }
    }
}
