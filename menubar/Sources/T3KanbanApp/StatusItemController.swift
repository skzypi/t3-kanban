import AppKit
import KanbanCore

/// The menu bar icon: grey board glyph, red "to answer" and yellow "to react" counters, "!" when T3 data cannot be read.
@MainActor
final class StatusItemController: NSObject {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    var onClick: (NSStatusBarButton) -> Void = { _ in }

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
            button.attributedTitle = Self.title(answer: answer, react: react)
            button.toolTip = "T3 Kanban: \(answer) do odpowiedzi, \(react) do reakcji"
        }
    }

    private static func symbol(_ name: String, _ label: String) -> NSImage? {
        let image = NSImage(systemSymbolName: name, accessibilityDescription: label)
        image?.isTemplate = true
        return image
    }

    private static func title(answer: Int, react: Int) -> NSAttributedString {
        let font = NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .semibold)
        let out = NSMutableAttributedString()
        for (value, color) in [(answer, NSColor.systemRed), (react, NSColor.systemYellow)] where value > 0 {
            out.append(NSAttributedString(string: " \(value)", attributes: [.font: font, .foregroundColor: color]))
        }
        return out
    }
}
