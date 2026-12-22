import AppKit
import KanbanCore

/// Native settings panel shown inside the popover in place of the board (Jost, black, red, hairlines).
/// It only displays and reports choices: `AppDelegate` saves them (`AppConfig.save`) and applies them.
@MainActor
final class SettingsView: NSView {
    struct Actions {
        var back: () -> Void
        /// Save and apply; returns a Polish error when saving failed.
        var change: (AppConfig) -> String?
        var restart: () -> Void
        var showLog: () -> Void
        var quit: () -> Void
        /// Current update state, read on build and on every `refreshUpdate()`.
        var updateInfo: () -> UpdateInfo
        var startUpdate: () -> Void
        var checkNow: () -> Void
        /// The updater's log (not the server log).
        var showUpdateLog: () -> Void
    }

    /// What the "Aktualizacje" block shows.
    struct UpdateInfo {
        var status: UpdateStatus
        var kind: InstallKind
        /// The last release a check offered (kept after a failed update, for a retry).
        var release: ReleaseInfo?
        /// `checkForUpdates` is on.
        var checking: Bool
    }

    private var config: AppConfig?
    private let actions: Actions
    private let errorLabel = NSTextField(labelWithString: "")
    private var restartButton: FlatButton!
    private let updateState = NSTextField(wrappingLabelWithString: "")
    private let updateNote = NSTextField(wrappingLabelWithString: "")
    private var updateButtons: NSStackView!
    private var updateButton: FlatButton!
    private var checkButton: FlatButton!
    private var updateLogButton: FlatButton!

    init(config: AppConfig?, version: String, actions: Actions) {
        self.config = config
        self.actions = actions
        super.init(frame: .zero)
        build(version: version)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    func setRestarting(_ running: Bool) { restartButton.isEnabled = !running }

    // MARK: layout

    private func build(version: String) {
        let header = makeHeader()

        let hasConfig = config != nil
        let login = ChoiceRow(title: "Uruchamiaj przy logowaniu", options: [("Tak", true), ("Nie", false)],
                              selected: LoginItem.isEnabled, enabled: LoginItem.isAvailable,
                              hint: LoginItem.isAvailable ? nil : "Tylko w zainstalowanej aplikacji.")
        login.onSelect = { [weak login] on in login?.select(LoginItem.set(on)) }

        let t3 = ChoiceRow(title: "Otwieraj tablicę przy starcie T3 Code", options: [("Tak", true), ("Nie", false)],
                           selected: config?.openBoardOnT3Launch ?? true, enabled: hasConfig)
        t3.onSelect = { [weak self] on in self?.update { $0.openBoardOnT3Launch = on } }

        let target = ChoiceRow(title: "Pełna tablica w", options: [("Oknie aplikacji", BoardTarget.window), ("Przeglądarce", .browser)],
                               selected: config?.fullBoardIn ?? .window, enabled: hasConfig)
        target.onSelect = { [weak self] value in self?.update { $0.fullBoardIn = value } }

        let icon = ChoiceRow(title: "Ikona pokazuje",
                             options: [("Oba liczniki", IconStyle.both), ("Do odpowiedzi", .answerOnly), ("Kropkę", .dot)],
                             selected: config?.iconStyle ?? .both, enabled: hasConfig)
        icon.onSelect = { [weak self] value in self?.update { $0.iconStyle = value } }

        let idle = ChoiceRow(title: "Uśpij serwer po",
                             options: AppConfig.idleExitMinuteChoices.map { ("\($0) min", $0) },
                             selected: config?.idleExitMinutes ?? AppConfig.defaultIdleExitMinutes, enabled: hasConfig,
                             hint: "Bez otwartej tablicy. Działa od następnego startu serwera.")
        idle.onSelect = { [weak self] value in self?.update { $0.idleExitMinutes = value } }

        errorLabel.font = Theme.font(11, .regular)
        errorLabel.textColor = Theme.red
        errorLabel.isHidden = true
        errorLabel.lineBreakMode = .byWordWrapping
        errorLabel.maximumNumberOfLines = 3

        idle.setEnabled(hasConfig && !(config?.phoneAccess ?? false))

        let phone = ChoiceRow(title: "Tablica z telefonu (przez T3)", options: [("Tak", true), ("Nie", false)],
                              selected: config?.phoneAccess ?? false, enabled: hasConfig,
                              hint: "Telefon: aplikacja T3 → wątek z tablicą → panel przeglądarki → localhost:3780. Serwer nie zasypia (~55 MB).")
        phone.onSelect = { [weak self, weak idle] on in
            idle?.setEnabled(!on)
            self?.update { $0.phoneAccess = on }
        }

        let updates = makeUpdates()
        let checkRow = ChoiceRow(title: "Sprawdzaj aktualizacje", options: [("Tak", true), ("Nie", false)],
                                 selected: config?.checkForUpdates ?? true, enabled: hasConfig)
        checkRow.onSelect = { [weak self] on in
            self?.update { $0.checkForUpdates = on }
            self?.refreshUpdate()
        }

        let rows = NSStackView(views: [login, t3, target, icon, idle, phone, updates, checkRow, errorLabel])
        rows.orientation = .vertical
        rows.alignment = .leading
        rows.spacing = 20
        rows.edgeInsets = NSEdgeInsets(top: 20, left: 24, bottom: 0, right: 24)

        restartButton = FlatButton("Uruchom ponownie serwer", target: self, action: #selector(restart))
        let log = FlatButton("Pokaż log", target: self, action: #selector(showLog))
        let quit = FlatButton("Zakończ T3 Kanban", hoverColor: Theme.text, restColor: Theme.red, target: self, action: #selector(quit))
        let versionLabel = NSTextField(labelWithAttributedString: Theme.caps(version, size: 9, color: Theme.muted, kern: 1.5))

        let bottom = NSStackView(views: [restartButton, log, quit])
        bottom.orientation = .vertical
        bottom.alignment = .leading
        bottom.spacing = 2

        let bottomHairline = Self.hairline()
        for v in [header, rows, bottomHairline, bottom, versionLabel] {
            v.translatesAutoresizingMaskIntoConstraints = false
            addSubview(v)
        }
        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: topAnchor),
            header.leadingAnchor.constraint(equalTo: leadingAnchor),
            header.trailingAnchor.constraint(equalTo: trailingAnchor),
            rows.topAnchor.constraint(equalTo: header.bottomAnchor),
            rows.leadingAnchor.constraint(equalTo: leadingAnchor),
            rows.trailingAnchor.constraint(equalTo: trailingAnchor),
            errorLabel.widthAnchor.constraint(equalTo: rows.widthAnchor, constant: -48),
            updates.widthAnchor.constraint(equalTo: rows.widthAnchor, constant: -48),
            bottomHairline.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 24),
            bottomHairline.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -24),
            bottomHairline.bottomAnchor.constraint(equalTo: bottom.topAnchor, constant: -10),
            bottomHairline.topAnchor.constraint(greaterThanOrEqualTo: rows.bottomAnchor, constant: 16),
            bottom.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 18),
            bottom.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -14),
            versionLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -24),
            versionLabel.lastBaselineAnchor.constraint(equalTo: quit.lastBaselineAnchor),
        ])
    }

    /// "Aktualizacje": state line, the note or dev line, and the buttons. Contents follow `refreshUpdate()`.
    private func makeUpdates() -> NSView {
        let title = NSTextField(labelWithAttributedString: Theme.caps("Aktualizacje", size: 10, color: Theme.muted, kern: 1.5))
        updateState.font = Theme.font(13, .regular)
        updateState.textColor = Theme.text
        updateState.preferredMaxLayoutWidth = 372
        updateNote.font = Theme.font(11, .regular)
        updateNote.textColor = Theme.muted
        updateNote.preferredMaxLayoutWidth = 372

        updateButton = FlatButton("Aktualizuj", outlined: true, target: self, action: #selector(startUpdate))
        checkButton = FlatButton("Sprawdź teraz", target: self, action: #selector(checkNow))
        updateLogButton = FlatButton("Pokaż log", target: self, action: #selector(showUpdateLog))
        updateButtons = NSStackView(views: [updateButton, checkButton, updateLogButton])
        updateButtons.orientation = .horizontal
        updateButtons.alignment = .centerY
        updateButtons.spacing = 8

        let block = NSStackView(views: [title, updateState, updateNote, updateButtons])
        block.orientation = .vertical
        block.alignment = .leading
        block.spacing = 6
        refreshUpdate()
        return block
    }

    /// Shows the current update state; called on build, on every status change and after the switch.
    func refreshUpdate() {
        let info = actions.updateInfo()
        let line = UpdatePolicy.stateLine(info.status)
        updateState.stringValue = line
        updateState.isHidden = line.isEmpty

        var offerUpdate = false
        var available = false
        switch info.status {
        case .available: available = true; offerUpdate = true
        case .updating, .updateFailed, .tooLong: offerUpdate = info.release != nil
        default: break
        }
        offerUpdate = offerUpdate && info.kind == .standard
        let failed = info.status == .updateFailed || info.status == .tooLong

        if offerUpdate {
            updateNote.stringValue = "Twoje dane i ustawienia zostają; własne zmiany w kodzie zapiszą się jako .patch."
        } else if available && info.kind == .developer {
            updateNote.stringValue = "Wersja deweloperska: przebuduj z repo (cd menubar && ./install.sh)"
        } else {
            updateNote.stringValue = ""
        }
        updateNote.isHidden = updateNote.stringValue.isEmpty

        updateButton.isHidden = !offerUpdate
        updateButton.isEnabled = info.status != .updating
        checkButton.isHidden = !info.checking
        updateLogButton.isHidden = !failed
        // Flat buttons carry 6 px of side padding; pull the row left so their text lines up with the rows.
        updateButtons.edgeInsets = NSEdgeInsets(top: 0, left: offerUpdate ? 0 : -6, bottom: 0, right: 0)
        updateButtons.isHidden = updateButton.isHidden && checkButton.isHidden && updateLogButton.isHidden
    }

    /// "← USTAWIENIA" with a hairline below, like the board header.
    private func makeHeader() -> NSView {
        let bar = NSView()
        let back = FlatButton("←  Ustawienia", hoverColor: Theme.text, restColor: Theme.text, target: self, action: #selector(back))
        back.toolTip = "Wróć do tablicy"
        let line = Self.hairline()
        for v in [back, line] {
            v.translatesAutoresizingMaskIntoConstraints = false
            bar.addSubview(v)
        }
        NSLayoutConstraint.activate([
            bar.heightAnchor.constraint(equalToConstant: 44),
            back.leadingAnchor.constraint(equalTo: bar.leadingAnchor, constant: 18),
            back.centerYAnchor.constraint(equalTo: bar.centerYAnchor),
            line.leadingAnchor.constraint(equalTo: bar.leadingAnchor),
            line.trailingAnchor.constraint(equalTo: bar.trailingAnchor),
            line.bottomAnchor.constraint(equalTo: bar.bottomAnchor),
        ])
        return bar
    }

    static func hairline() -> NSView {
        let v = NSView()
        v.wantsLayer = true
        v.layer?.backgroundColor = Theme.line.cgColor
        v.translatesAutoresizingMaskIntoConstraints = false
        v.heightAnchor.constraint(equalToConstant: 1).isActive = true
        return v
    }

    // MARK: actions

    private func update(_ change: (inout AppConfig) -> Void) {
        guard var next = config else { return }
        change(&next)
        guard next != config else { return }
        config = next
        let error = actions.change(next)
        errorLabel.stringValue = error ?? ""
        errorLabel.isHidden = error == nil
    }

    @objc private func back() { actions.back() }
    @objc private func restart() { actions.restart() }
    @objc private func showLog() { actions.showLog() }
    @objc private func quit() { actions.quit() }
    @objc private func startUpdate() { actions.startUpdate() }
    @objc private func checkNow() { actions.checkNow() }
    @objc private func showUpdateLog() { actions.showUpdateLog() }
}

/// One setting: small caps title, then the options in a row. The chosen one is bright with a red
/// underline, the others muted. Optional hint line below.
@MainActor
final class ChoiceRow<Value: Equatable>: NSStackView {
    var onSelect: (Value) -> Void = { _ in }
    private let values: [Value]
    private var buttons: [ChoiceButton] = []

    init(title: String, options: [(String, Value)], selected: Value, enabled: Bool = true, hint: String? = nil) {
        values = options.map(\.1)
        super.init(frame: .zero)
        orientation = .vertical
        alignment = .leading
        spacing = 6

        let label = NSTextField(labelWithAttributedString: Theme.caps(title, size: 10, color: Theme.muted, kern: 1.5))
        let choices = NSStackView()
        choices.orientation = .horizontal
        choices.spacing = 18
        for (i, option) in options.enumerated() {
            let b = ChoiceButton(option.0, target: self, action: #selector(choose(_:)))
            b.tag = i
            b.setAccessibilityLabel("\(title): \(option.0)")
            b.isEnabled = enabled
            buttons.append(b)
            choices.addArrangedSubview(b)
        }
        addArrangedSubview(label)
        addArrangedSubview(choices)
        if let hint {
            let h = NSTextField(labelWithString: hint)
            h.font = Theme.font(11, .regular)
            h.textColor = Theme.muted
            h.lineBreakMode = .byWordWrapping
            h.maximumNumberOfLines = 3
            h.preferredMaxLayoutWidth = 372
            addArrangedSubview(h)
        }
        select(selected)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    func setEnabled(_ enabled: Bool) { buttons.forEach { $0.isEnabled = enabled } }

    func select(_ value: Value) {
        for (b, v) in zip(buttons, values) { b.isChosen = v == value }
    }

    @objc private func choose(_ sender: NSButton) {
        let value = values[sender.tag]
        select(value)
        onSelect(value)
    }
}

/// Option text in a `ChoiceRow`.
@MainActor
final class ChoiceButton: NSButton {
    override class var cellClass: AnyClass? { get { PlainTitleCell.self } set {} }

    private let label: String
    private let underline = CALayer()
    var isChosen = false { didSet { refresh() } }
    private var hovering = false { didSet { refresh() } }

    init(_ label: String, target: AnyObject?, action: Selector) {
        self.label = label
        super.init(frame: .zero)
        self.target = target
        self.action = action
        isBordered = false
        wantsLayer = true
        underline.backgroundColor = Theme.red.cgColor
        layer?.addSublayer(underline)
        setAccessibilityRole(.radioButton)
        refresh()
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override var intrinsicContentSize: NSSize {
        let s = attributedTitle.size()
        return NSSize(width: ceil(s.width), height: 24)
    }

    override var isEnabled: Bool { didSet { refresh() } }

    override func layout() {
        super.layout()
        underline.frame = CGRect(x: 0, y: isFlipped ? bounds.height - 2 : 1, width: bounds.width, height: 1)
    }

    private func refresh() {
        let color: NSColor = !isEnabled ? Theme.disabled : (isChosen || hovering ? Theme.text : Theme.muted)
        attributedTitle = Theme.caps(label, size: 11, weight: isChosen ? .semibold : .medium, color: color)
        underline.isHidden = !isChosen
        setAccessibilityValue(isChosen)
        invalidateIntrinsicContentSize()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }

    override func mouseEntered(with event: NSEvent) { hovering = true }
    override func mouseExited(with event: NSEvent) { hovering = false }
    override func resetCursorRects() { if isEnabled { addCursorRect(bounds, cursor: .pointingHand) } }
}
