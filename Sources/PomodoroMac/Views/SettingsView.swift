import AppKit
import PomodoroCore

/// Exact 1:1 Web App `ThemePicker` circular color swatch with bottom-right ambient glow orb & active ring.
private final class ThemeSwatchButton: NSControl {
    private let theme: PomodoroThemeName
    private let swatchPalette: PomodoroPalette
    private let isSelected: Bool
    private let activePalette: PomodoroPalette
    private let onSelect: () -> Void

    init(theme: PomodoroThemeName, isSelected: Bool, activePalette: PomodoroPalette, onSelect: @escaping () -> Void) {
        self.theme = theme
        self.swatchPalette = .palette(for: theme)
        self.isSelected = isSelected
        self.activePalette = activePalette
        self.onSelect = onSelect
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        let orb = ThemeOrbView(swatchPalette: swatchPalette, isSelected: isSelected, ringColor: activePalette.fg, borderColor: activePalette.hairline)
        orb.translatesAutoresizingMaskIntoConstraints = false

        let lbl = NSTextField(labelWithString: theme.label)
        lbl.font = NSFont.systemFont(ofSize: 13, weight: isSelected ? .bold : .medium)
        lbl.textColor = activePalette.fg
        lbl.alignment = .center

        let stack = NSStackView(views: [orb, lbl])
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 6
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            orb.widthAnchor.constraint(equalToConstant: 56),
            orb.heightAnchor.constraint(equalToConstant: 56),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 2),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -2)
        ])
        setAccessibilityRole(.radioButton)
        setAccessibilityLabel(theme.label)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func mouseUp(with event: NSEvent) {
        if bounds.contains(convert(event.locationInWindow, from: nil)) {
            onSelect()
        }
    }
}

private final class ThemeOrbView: NSView {
    let swatchPalette: PomodoroPalette
    let isSelected: Bool
    let ringColor: NSColor
    let borderColor: NSColor

    init(swatchPalette: PomodoroPalette, isSelected: Bool, ringColor: NSColor, borderColor: NSColor) {
        self.swatchPalette = swatchPalette
        self.isSelected = isSelected
        self.ringColor = ringColor
        self.borderColor = borderColor
        super.init(frame: .zero)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ dirtyRect: NSRect) {
        let outer = bounds.insetBy(dx: 1.5, dy: 1.5)
        if isSelected {
            let ring = NSBezierPath(ovalIn: outer)
            ring.lineWidth = 2.0
            ringColor.setStroke()
            ring.stroke()
        }

        let inner = bounds.insetBy(dx: 5, dy: 5)
        let clip = NSBezierPath(ovalIn: inner)
        NSGraphicsContext.saveGraphicsState()
        clip.addClip()
        swatchPalette.bg.setFill()
        inner.fill()

        // Bottom-right glow circle matching ThemePicker.tsx
        let glowRect = NSRect(x: inner.maxX - 24, y: inner.minY - 6, width: 32, height: 32)
        swatchPalette.glows.0.withAlphaComponent(0.85).setFill()
        NSBezierPath(ovalIn: glowRect).fill()
        NSGraphicsContext.restoreGraphicsState()

        let stroke = NSBezierPath(ovalIn: inner)
        stroke.lineWidth = 1
        borderColor.setStroke()
        stroke.stroke()
    }
}

/// Web App-styled Settings screen (`app/(tabs)/settings.tsx`):
/// - `Darstellung` card with the 5 iconic circular `ThemePicker` orbs
/// - `Menüleiste & Dock` glass list card (macOS taskbar integration!)
/// - `Timer & Benachrichtigungen`, `Tags & Projekte`, `Synchronisierung`, `Demo & Updates` in `Glass(radius: 26)` cards
final class SettingsView: NSView {
    private let state: AppState
    private let scrollView = NSScrollView()
    private let contentStack = NSStackView()

    private let backendField = NSTextField()
    private let userIdField = NSTextField()

    init(state: AppState) {
        self.state = state
        super.init(frame: .zero)
        setupUI()
        refresh()
    }

    required init?(coder: NSCoder) { fatalError() }

    private func setupUI() {
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.scrollerStyle = .overlay
        addSubview(scrollView)

        let docView = FlippedClipContentView()
        docView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.documentView = docView

        contentStack.orientation = .vertical
        contentStack.alignment = .leading
        contentStack.spacing = 14
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        docView.addSubview(contentStack)

        NSLayoutConstraint.activate([
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor),
            docView.widthAnchor.constraint(equalTo: scrollView.widthAnchor),
            contentStack.leadingAnchor.constraint(equalTo: docView.leadingAnchor, constant: 16),
            contentStack.trailingAnchor.constraint(equalTo: docView.trailingAnchor, constant: -16),
            contentStack.topAnchor.constraint(equalTo: docView.topAnchor, constant: 8),
            contentStack.bottomAnchor.constraint(equalTo: docView.bottomAnchor, constant: -24)
        ])
    }

    func refresh() {
        let p = state.palette
        contentStack.arrangedSubviews.forEach { $0.removeFromSuperview() }

        let title = NSTextField(labelWithString: "Einstellungen")
        title.font = PomodoroTypography.pageTitle
        title.textColor = p.fg
        contentStack.addArrangedSubview(title)

        contentStack.addArrangedSubview(buildThemePickerCard())
        contentStack.addArrangedSubview(buildTaskbarSection())
        contentStack.addArrangedSubview(buildTimerSection())
        contentStack.addArrangedSubview(buildTagsSection())
        contentStack.addArrangedSubview(buildSyncSection())
        contentStack.addArrangedSubview(buildDemoAndUpdatesSection())

        for view in contentStack.arrangedSubviews where view !== title {
            view.widthAnchor.constraint(equalTo: contentStack.widthAnchor).isActive = true
        }
    }

    // MARK: - 1. Darstellung (Web App circular ThemePicker orbs!)

    private func buildThemePickerCard() -> NSView {
        let p = state.palette
        let s = state.settings

        let swatchRow = NSStackView()
        swatchRow.orientation = .horizontal
        swatchRow.distribution = .fillEqually
        swatchRow.spacing = 6
        for theme in PomodoroThemeName.allCases {
            let orb = ThemeSwatchButton(theme: theme, isSelected: s.theme == theme, activePalette: p) { [weak self] in
                self?.state.updateSettings { $0.theme = theme }
            }
            swatchRow.addArrangedSubview(orb)
        }

        let glassToggle = makeToggleRow(
            title: "Glas-Effekte",
            subtitle: "Halbtransparente Flächen (respektiert Transparenz reduzieren).",
            isOn: s.glassEffectsEnabled
        ) { [weak self] on in
            self?.state.updateSettings { $0.glassEffectsEnabled = on }
        }

        return makeGlassGroup(title: "Darstellung", rows: [swatchRow, glassToggle])
    }

    // MARK: - 2. Menüleiste & Dock (Taskleisten-Integration)

    private func buildTaskbarSection() -> NSView {
        let s = state.settings
        var rows: [NSView] = []

        rows.append(makeToggleRow(
            title: "Symbol & Live-Timer in der Menüleiste",
            subtitle: "Fortschrittsring, Restzeit und Popover rechts oben. Läuft auch ohne Fenster weiter.",
            isOn: s.showMenuBarItem
        ) { [weak self] on in
            self?.state.updateSettings { $0.showMenuBarItem = on }
        })

        let modePop = NSPopUpButton(frame: .zero, pullsDown: false)
        for m in MenuBarDisplayMode.allCases { modePop.addItem(withTitle: m.label) }
        modePop.selectItem(at: MenuBarDisplayMode.allCases.firstIndex(of: s.menuBarDisplayMode) ?? 0)
        modePop.target = self
        modePop.action = #selector(menuBarModeChanged(_:))
        rows.append(makeControlRow(title: "Menüleisten-Anzeige", subtitle: nil, control: modePop))

        let dockPop = NSPopUpButton(frame: .zero, pullsDown: false)
        for d in DockBadgeMode.allCases { dockPop.addItem(withTitle: d.label) }
        dockPop.selectItem(at: DockBadgeMode.allCases.firstIndex(of: s.dockBadgeMode) ?? 0)
        dockPop.target = self
        dockPop.action = #selector(dockBadgeModeChanged(_:))
        rows.append(makeControlRow(title: "Dock-Symbol-Badge", subtitle: nil, control: dockPop))

        rows.append(makeToggleRow(
            title: "Dock-Symbol bei geschlossenem Fenster ausblenden",
            subtitle: "Reiner Menüleisten-Betrieb (wenn das Menüleisten-Symbol aktiv ist).",
            isOn: s.hideDockIconWhenClosed
        ) { [weak self] on in
            self?.state.updateSettings { $0.hideDockIconWhenClosed = on }
        })

        rows.append(makeToggleRow(
            title: "Globale Tastenkürzel (⌃⌥⌘P · ⌃⌥⌘S)",
            subtitle: "Popover umschalten & Timer aus jeder App starten/pausieren.",
            isOn: s.globalHotkeysEnabled
        ) { [weak self] on in
            self?.state.updateSettings { $0.globalHotkeysEnabled = on }
        })

        return makeGlassGroup(title: "Menüleiste & Dock", rows: rows)
    }

    // MARK: - 3. Timer & Benachrichtigungen

    private func buildTimerSection() -> NSView {
        let s = state.settings
        let ts = state.timerState
        var rows: [NSView] = []

        rows.append(makeStepperRow(title: "Fokus", value: "\(ts.focusMinutes) Min.", onMinus: { [weak self] in
            self?.state.setTimerDurations(focus: TimerEngine.stepDurationMinutes(current: ts.focusMinutes, direction: -1))
        }, onPlus: { [weak self] in
            self?.state.setTimerDurations(focus: TimerEngine.stepDurationMinutes(current: ts.focusMinutes, direction: 1))
        }))
        rows.append(makeStepperRow(title: "Kurze Pause", value: "\(ts.shortBreakMinutes) Min.", onMinus: { [weak self] in
            self?.state.setTimerDurations(shortBreak: TimerEngine.stepDurationMinutes(current: ts.shortBreakMinutes, direction: -1))
        }, onPlus: { [weak self] in
            self?.state.setTimerDurations(shortBreak: TimerEngine.stepDurationMinutes(current: ts.shortBreakMinutes, direction: 1))
        }))
        rows.append(makeStepperRow(title: "Lange Pause", value: "\(ts.longBreakMinutes) Min.", onMinus: { [weak self] in
            self?.state.setTimerDurations(longBreak: TimerEngine.stepDurationMinutes(current: ts.longBreakMinutes, direction: -1))
        }, onPlus: { [weak self] in
            self?.state.setTimerDurations(longBreak: TimerEngine.stepDurationMinutes(current: ts.longBreakMinutes, direction: 1))
        }))

        rows.append(makeToggleRow(
            title: "Automatisch zu Pausen wechseln",
            subtitle: "Nach einer Fokus-Session steht direkt die passende Pause bereit.",
            isOn: s.autoSwitchToBreaks
        ) { [weak self] on in
            self?.state.updateSettings { $0.autoSwitchToBreaks = on }
        })

        let goalPop = NSPopUpButton(frame: .zero, pullsDown: false)
        goalPop.addItem(withTitle: "Aus")
        var goalValues: [Double?] = [nil]
        var step = PomodoroConstants.dailyFocusGoalStepHours
        while step <= PomodoroConstants.dailyFocusGoalMaxHours + 0.01 {
            goalValues.append(step)
            let label = step.truncatingRemainder(dividingBy: 1) == 0 ? "\(Int(step)) Std." : String(format: "%.1f Std.", step).replacingOccurrences(of: ".", with: ",")
            goalPop.addItem(withTitle: label)
            step += PomodoroConstants.dailyFocusGoalStepHours
        }
        if let cur = s.notifications.dailyFocusGoalHours, let idx = goalValues.firstIndex(where: { $0 != nil && abs($0! - cur) < 0.05 }) {
            goalPop.selectItem(at: idx)
        } else {
            goalPop.selectItem(at: 0)
        }
        goalPop.target = self
        goalPop.action = #selector(dailyGoalChanged(_:))
        rows.append(makeControlRow(title: "Tagesziel Fokuszeit", subtitle: nil, control: goalPop))

        rows.append(makeToggleRow(
            title: "Benachrichtigungen & Signalton",
            subtitle: "Mitteilung und Hinweiston bei Fokus- und Pausen-Ende.",
            isOn: s.notifications.notifyOnFocusEnd || s.notifications.notifyOnBreakEnd
        ) { [weak self] on in
            NotificationService.shared.requestAuthorizationIfNeeded()
            self?.state.updateSettings {
                $0.notifications.notifyOnFocusEnd = on
                $0.notifications.notifyOnBreakEnd = on
                $0.notifications.playSoundOnEnd = on
            }
        })

        rows.append(makeToggleRow(
            title: "LaMetric-Webhook beim Tagesziel",
            subtitle: "Sendet einmalig POST /learned-time/lametric beim Erreichen.",
            isOn: s.notifications.triggerLaMetricOnDailyGoal
        ) { [weak self] on in
            self?.state.updateSettings { $0.notifications.triggerLaMetricOnDailyGoal = on }
        })

        return makeGlassGroup(title: "Timer & Benachrichtigungen", rows: rows)
    }

    // MARK: - 4. Tags & Projekte

    private func buildTagsSection() -> NSView {
        let p = state.palette
        var rows: [NSView] = []

        let newTag = PillButton(title: "Neuer Tag", icon: VectorIcons.icon(.plus, size: 12), style: .primary) { [weak self] in
            self?.presentNewTagSheet()
        }
        newTag.palette = p
        let newGrp = PillButton(title: "Neues Projekt", icon: VectorIcons.icon(.plus, size: 12), style: .secondary) { [weak self] in
            self?.presentNewGroupSheet()
        }
        newGrp.palette = p
        let actions = NSStackView(views: [newTag, newGrp, NSView()])
        actions.orientation = .horizontal
        actions.spacing = 8
        rows.append(actions)

        for tag in state.tags where !tag.isDeleted {
            let dot = ColorDotView(diameter: 10, color: NSColor.fromHex(tag.color) ?? p.muted)
            let name = NSTextField(labelWithString: "\(tag.name)\(tag.isCompleted ? " (Abgeschlossen)" : "")")
            name.font = PomodoroTypography.bodyMedium
            name.textColor = tag.isCompleted ? p.muted : p.fg

            let del = PillButton(icon: VectorIcons.icon(.trash, size: 12), style: .danger) { [weak self] in
                self?.state.deleteTag(tag)
            }
            del.palette = p
            del.isHidden = (tag.id == PomodoroConstants.generalTagID)

            let row = NSStackView(views: [dot, name, NSView(), del])
            row.orientation = .horizontal
            row.alignment = .centerY
            row.spacing = 8
            rows.append(row)
        }

        return makeGlassGroup(title: "Tags & Projekte", rows: rows)
    }

    // MARK: - 5. Synchronisierung & Verbindung

    private func buildSyncSection() -> NSView {
        let p = state.palette
        let s = state.settings
        var rows: [NSView] = []

        let syncBtn = PillButton(title: state.isSyncBusy ? "Läuft…" : "Synchronisieren", icon: VectorIcons.icon(.sync, size: 13), style: .primary) { [weak self] in
            self?.state.syncNow()
        }
        syncBtn.palette = p
        syncBtn.isEnabled = !state.isSyncBusy
        let pending = state.syncQueue.filter { $0.status != .synced }.count
        let syncSub = state.lastSyncError
            ?? (state.lastSyncDate.map { "Zuletzt \(PomodoroDate.formatTimeLabel($0)) · \(pending) ausstehend" } ?? "Ausstehend: \(pending)")
        rows.append(makeControlRow(title: "Jetzt synchronisieren", subtitle: syncSub, control: syncBtn))

        rows.append(makeToggleRow(
            title: "Timer & Stoppuhr live synchronisieren",
            subtitle: "Gleicht laufende Timer & Stoppuhr alle 3 s über GET/PUT /timer/live ab.",
            isOn: s.liveTimerSyncEnabled
        ) { [weak self] on in
            self?.state.updateSettings { $0.liveTimerSyncEnabled = on }
        })

        backendField.stringValue = s.backendUrl
        backendField.placeholderString = "http://localhost:3000"
        backendField.widthAnchor.constraint(equalToConstant: 200).isActive = true
        let saveUrl = PillButton(title: "Sichern", style: .secondary) { [weak self] in
            guard let self = self else { return }
            let clean = self.backendField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !clean.isEmpty else { return }
            self.state.updateSettings { $0.backendUrl = clean }
            self.state.postToast("Backend-Adresse gespeichert")
        }
        saveUrl.palette = p
        rows.append(makeControlRow(title: "Backend-URL", subtitle: nil, control: NSStackView(views: [backendField, saveUrl])))

        userIdField.stringValue = state.userId ?? ""
        userIdField.placeholderString = "UUID (Schlüsselbund)"
        userIdField.widthAnchor.constraint(equalToConstant: 165).isActive = true
        let setUid = PillButton(title: "OK", style: .secondary) { [weak self] in
            guard let self = self else { return }
            if case .failure(let err) = self.state.setUserId(self.userIdField.stringValue) {
                self.state.postToast(err.localizedDescription, isError: true)
            }
        }
        setUid.palette = p
        let newUid = PillButton(title: "Neu", style: .subtle) { [weak self] in _ = self?.state.generateNewUserId() }
        newUid.palette = p
        rows.append(makeControlRow(title: "userId (UUID)", subtitle: nil, control: NSStackView(views: [userIdField, setUid, newUid])))

        if !state.deletedSessions.isEmpty {
            let restoreBtn = PillButton(title: "Wiederherstellen (\(state.deletedSessions.count))", style: .secondary) { [weak self] in
                if let first = self?.state.deletedSessions.first { self?.state.restoreSession(first) }
            }
            restoreBtn.palette = p
            rows.append(makeControlRow(title: "Gelöschte Sessions", subtitle: nil, control: restoreBtn))
        }

        return makeGlassGroup(title: "Synchronisierung", rows: rows)
    }

    // MARK: - 6. Demo & Updates

    private func buildDemoAndUpdatesSection() -> NSView {
        let p = state.palette
        var rows: [NSView] = []

        rows.append(makeToggleRow(
            title: "Demo-Modus (erfundene Daten)",
            subtitle: "Alle Ansichten lokal im Arbeitsspeicher testen.",
            isOn: state.isDemoMode
        ) { [weak self] on in
            self?.state.setDemoMode(on)
        })

        let checkBtn = PillButton(title: "Prüfen", style: .secondary) { AppUpdater.shared.check() }
        checkBtn.palette = p
        checkBtn.isEnabled = AppUpdater.shared.isAvailable
        rows.append(makeControlRow(
            title: "App-Updates (Sparkle 2.9.6)",
            subtitle: AppUpdater.shared.isAvailable ? "Automatische Updates aktiv" : "Nur im installierten App-Bundle aktiv",
            control: checkBtn
        ))

        return makeGlassGroup(title: "App", rows: rows)
    }

    // MARK: - Glass List Group Helpers

    private func makeGlassGroup(title: String, rows: [NSView]) -> NSView {
        let p = state.palette
        let wrap = NSStackView()
        wrap.orientation = .vertical
        wrap.alignment = .leading
        wrap.spacing = 6

        let hdr = NSTextField(labelWithString: title)
        hdr.font = PomodoroTypography.sectionTitle
        hdr.textColor = p.sub
        let hdrPad = NSStackView(views: [hdr])
        hdrPad.edgeInsets = NSEdgeInsets(top: 4, left: 8, bottom: 0, right: 8)
        wrap.addArrangedSubview(hdrPad)

        let card = GlassCardView(cornerRadius: 26)
        card.palette = p
        card.isGlassEnabled = state.settings.glassEffectsEnabled
        card.translatesAutoresizingMaskIntoConstraints = false
        wrap.addArrangedSubview(card)
        card.widthAnchor.constraint(equalTo: wrap.widthAnchor).isActive = true

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 0
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 18),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -18),
            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 6),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -6)
        ])

        for (i, row) in rows.enumerated() {
            if i > 0 {
                let sep = NSView()
                sep.wantsLayer = true
                sep.layer?.backgroundColor = p.hairline.cgColor
                sep.translatesAutoresizingMaskIntoConstraints = false
                stack.addArrangedSubview(sep)
                sep.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
                sep.heightAnchor.constraint(equalToConstant: 1).isActive = true
            }
            let padded = NSStackView(views: [row])
            padded.orientation = .horizontal
            padded.edgeInsets = NSEdgeInsets(top: 10, left: 0, bottom: 10, right: 0)
            stack.addArrangedSubview(padded)
            padded.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
            row.widthAnchor.constraint(equalTo: padded.widthAnchor).isActive = true
        }
        return wrap
    }

    private func makeToggleRow(title: String, subtitle: String?, isOn: Bool, onChange: @escaping (Bool) -> Void) -> NSView {
        makeControlRow(title: title, subtitle: subtitle, control: ClosureCheckButton(isOn: isOn, onChange: onChange))
    }

    private func makeControlRow(title: String, subtitle: String?, control: NSView) -> NSView {
        let p = state.palette
        let t = NSTextField(labelWithString: title)
        t.font = NSFont.systemFont(ofSize: 15, weight: .semibold)
        t.textColor = p.fg

        var leftViews: [NSView] = [t]
        if let subtitle = subtitle, !subtitle.isEmpty {
            let sub = NSTextField(wrappingLabelWithString: subtitle)
            sub.font = PomodoroTypography.meta
            sub.textColor = p.sub
            leftViews.append(sub)
        }
        let left = NSStackView(views: leftViews)
        left.orientation = .vertical
        left.alignment = .leading
        left.spacing = 2

        let row = NSStackView(views: [left, NSView(), control])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 12
        return row
    }

    private func makeStepperRow(title: String, value: String, onMinus: @escaping () -> Void, onPlus: @escaping () -> Void) -> NSView {
        let p = state.palette
        let minus = PillButton(icon: VectorIcons.icon(.minus, size: 12), style: .secondary, onClick: onMinus)
        let plus = PillButton(icon: VectorIcons.icon(.plus, size: 12), style: .secondary, onClick: onPlus)
        minus.palette = p; minus.cornerRadius = 14
        plus.palette = p; plus.cornerRadius = 14
        let val = NSTextField(labelWithString: value)
        val.font = NSFont.monospacedDigitSystemFont(ofSize: 15, weight: .semibold)
        val.textColor = p.fg
        val.alignment = .center
        val.widthAnchor.constraint(equalToConstant: 62).isActive = true
        return makeControlRow(title: title, subtitle: nil, control: NSStackView(views: [minus, val, plus]))
    }

    // MARK: - Actions

    @objc private func menuBarModeChanged(_ sender: NSPopUpButton) {
        let idx = sender.indexOfSelectedItem
        guard idx >= 0 && idx < MenuBarDisplayMode.allCases.count else { return }
        state.updateSettings { $0.menuBarDisplayMode = MenuBarDisplayMode.allCases[idx] }
    }

    @objc private func dockBadgeModeChanged(_ sender: NSPopUpButton) {
        let idx = sender.indexOfSelectedItem
        guard idx >= 0 && idx < DockBadgeMode.allCases.count else { return }
        state.updateSettings { $0.dockBadgeMode = DockBadgeMode.allCases[idx] }
    }

    @objc private func dailyGoalChanged(_ sender: NSPopUpButton) {
        let idx = sender.indexOfSelectedItem
        let hours: Double? = idx <= 0 ? nil : Double(idx) * PomodoroConstants.dailyFocusGoalStepHours
        state.updateSettings { $0.notifications.dailyFocusGoalHours = hours }
    }

    private func presentNewTagSheet() {
        let alert = NSAlert()
        alert.messageText = "Neuen Tag anlegen"
        alert.addButton(withTitle: "Erstellen")
        alert.addButton(withTitle: "Abbrechen")

        let nameField = NSTextField()
        nameField.placeholderString = "z. B. Mathe, Lesen…"
        let colorPop = NSPopUpButton(frame: .zero, pullsDown: false)
        for hex in TagColorSwatches.hexColors { colorPop.addItem(withTitle: hex) }
        let groupPop = NSPopUpButton(frame: .zero, pullsDown: false)
        let groups = state.tagGroups.filter { !$0.isDeleted && !$0.isCompleted }
        for g in groups { groupPop.addItem(withTitle: g.name) }

        let form = NSStackView(views: [
            NSTextField(labelWithString: "Name:"), nameField,
            NSTextField(labelWithString: "Farbe:"), colorPop,
            NSTextField(labelWithString: "Projekt:"), groupPop
        ])
        form.orientation = .vertical
        form.alignment = .leading
        form.spacing = 6
        form.frame = NSRect(x: 0, y: 0, width: 280, height: 150)
        for v in [nameField, colorPop, groupPop] { v.widthAnchor.constraint(equalToConstant: 270).isActive = true }
        alert.accessoryView = form

        let handle: (NSApplication.ModalResponse) -> Void = { [weak self] resp in
            guard let self = self, resp == .alertFirstButtonReturn else { return }
            let hex = TagColorSwatches.hexColors[max(0, min(TagColorSwatches.hexColors.count - 1, colorPop.indexOfSelectedItem))]
            let gid = (groupPop.indexOfSelectedItem >= 0 && groupPop.indexOfSelectedItem < groups.count) ? groups[groupPop.indexOfSelectedItem].id : PomodoroConstants.generalTagGroupID
            self.state.createTag(name: nameField.stringValue, color: hex, groupId: gid)
        }
        if let win = window { alert.beginSheetModal(for: win, completionHandler: handle) }
        else { handle(alert.runModal()) }
    }

    private func presentNewGroupSheet() {
        let alert = NSAlert()
        alert.messageText = "Neues Projekt (Tag-Gruppe)"
        alert.addButton(withTitle: "Erstellen")
        alert.addButton(withTitle: "Abbrechen")

        let nameField = NSTextField()
        nameField.placeholderString = "z. B. Studium, Arbeit, Privat"
        nameField.frame = NSRect(x: 0, y: 0, width: 260, height: 24)
        alert.accessoryView = nameField

        let handle: (NSApplication.ModalResponse) -> Void = { [weak self] resp in
            guard let self = self, resp == .alertFirstButtonReturn else { return }
            self.state.createTagGroup(name: nameField.stringValue)
        }
        if let win = window { alert.beginSheetModal(for: win, completionHandler: handle) }
        else { handle(alert.runModal()) }
    }
}

private final class ClosureCheckButton: NSButton {
    private let onChange: (Bool) -> Void

    init(isOn: Bool, onChange: @escaping (Bool) -> Void) {
        self.onChange = onChange
        super.init(frame: .zero)
        setButtonType(.switch)
        title = ""
        state = isOn ? .on : .off
        target = self
        action = #selector(toggled)
    }

    required init?(coder: NSCoder) { fatalError() }

    @objc private func toggled() { onChange(state == .on) }
}
