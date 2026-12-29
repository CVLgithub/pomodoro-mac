import AppKit
import PomodoroCore

/// Comprehensive Settings screen: Menüleiste & Dock integration, 5 Farbwelten themes, Timer/Notifications,
/// Tags & Projekte CRUD, Backend Sync / Live-Sync / Sync-Queue / Trash / Demo Mode / Sparkle Updates.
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
        addSubview(scrollView)

        let docView = FlippedClipContentView()
        docView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.documentView = docView

        contentStack.orientation = .vertical
        contentStack.alignment = .leading
        contentStack.spacing = 18
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        docView.addSubview(contentStack)

        NSLayoutConstraint.activate([
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor),
            docView.widthAnchor.constraint(equalTo: scrollView.widthAnchor),
            contentStack.leadingAnchor.constraint(equalTo: docView.leadingAnchor, constant: 24),
            contentStack.trailingAnchor.constraint(equalTo: docView.trailingAnchor, constant: -24),
            contentStack.topAnchor.constraint(equalTo: docView.topAnchor, constant: 20),
            contentStack.bottomAnchor.constraint(equalTo: docView.bottomAnchor, constant: -32)
        ])
    }

    func refresh() {
        let p = state.palette
        contentStack.arrangedSubviews.forEach { $0.removeFromSuperview() }

        let title = NSTextField(labelWithString: "Einstellungen")
        title.font = PomodoroTypography.pageTitle
        title.textColor = p.fg
        contentStack.addArrangedSubview(title)

        contentStack.addArrangedSubview(buildTaskbarSection())
        contentStack.addArrangedSubview(buildAppearanceSection())
        contentStack.addArrangedSubview(buildTimerAndNotificationsSection())
        contentStack.addArrangedSubview(buildTagsSection())
        contentStack.addArrangedSubview(buildConnectionAndSyncSection())
        contentStack.addArrangedSubview(buildUpdatesAndDemoSection())

        for view in contentStack.arrangedSubviews where view !== title {
            view.widthAnchor.constraint(equalTo: contentStack.widthAnchor).isActive = true
        }
    }

    // MARK: - 1. Menüleiste & Dock (Taskleisten-Integration)

    private func buildTaskbarSection() -> NSView {
        let s = state.settings
        var rows: [NSView] = []

        rows.append(makeToggleRow(
            title: "Symbol & Live-Timer in der Menüleiste",
            subtitle: "Zeigt Fortschrittsring, Restzeit und interaktives Popover rechts oben. App läuft auch bei geschlossenem Fenster weiter.",
            isOn: s.showMenuBarItem
        ) { [weak self] on in
            self?.state.updateSettings { $0.showMenuBarItem = on }
        })

        let modePop = NSPopUpButton(frame: .zero, pullsDown: false)
        for m in MenuBarDisplayMode.allCases { modePop.addItem(withTitle: m.label) }
        modePop.selectItem(at: MenuBarDisplayMode.allCases.firstIndex(of: s.menuBarDisplayMode) ?? 0)
        modePop.target = self
        modePop.action = #selector(menuBarModeChanged(_:))
        rows.append(makeControlRow(title: "Menüleisten-Anzeige", subtitle: "Was direkt neben dem Symbol in der Leiste steht", control: modePop))

        let dockPop = NSPopUpButton(frame: .zero, pullsDown: false)
        for d in DockBadgeMode.allCases { dockPop.addItem(withTitle: d.label) }
        dockPop.selectItem(at: DockBadgeMode.allCases.firstIndex(of: s.dockBadgeMode) ?? 0)
        dockPop.target = self
        dockPop.action = #selector(dockBadgeModeChanged(_:))
        rows.append(makeControlRow(title: "Dock-Symbol-Badge", subtitle: "Live-Anzeige direkt am Programm-Symbol im Dock", control: dockPop))

        rows.append(makeToggleRow(
            title: "Dock-Symbol bei geschlossenem Fenster ausblenden",
            subtitle: "Reiner Menüleisten-Betrieb (nur aktiv, wenn das Menüleisten-Symbol eingeschaltet ist).",
            isOn: s.hideDockIconWhenClosed
        ) { [weak self] on in
            self?.state.updateSettings { $0.hideDockIconWhenClosed = on }
        })

        rows.append(makeToggleRow(
            title: "Globale Tastenkürzel (⌃⌥⌘P Popover · ⌃⌥⌘S Start/Pause)",
            subtitle: "Steuert Pomodoro aus jeder anderen App heraus ohne Bedienungshilfen-Freigabe.",
            isOn: s.globalHotkeysEnabled
        ) { [weak self] on in
            self?.state.updateSettings { $0.globalHotkeysEnabled = on }
        })

        return makeSectionCard(title: "Menüleiste & Dock", rows: rows)
    }

    // MARK: - 2. Darstellung (5 Farbwelten + Glas)

    private func buildAppearanceSection() -> NSView {
        let p = state.palette
        let s = state.settings

        let themeRow = NSStackView()
        themeRow.orientation = .horizontal
        themeRow.spacing = 8
        for theme in PomodoroThemeName.allCases {
            let btn = PillButton(title: theme.label, style: s.theme == theme ? .primary : .secondary) { [weak self] in
                self?.state.updateSettings { $0.theme = theme }
            }
            btn.palette = p
            btn.cornerRadius = 10
            themeRow.addArrangedSubview(btn)
        }

        let themeWrap = makeControlRow(title: "Farbwelt", subtitle: "Alle fünf Pomodoro-Farbwelten (nur lokal gespeichert)", control: themeRow)
        let glassRow = makeToggleRow(
            title: "Glas-Effekte (NSVisualEffectView)",
            subtitle: "Halbtransparente Karten. Respektiert automatisch macOS „Transparenz reduzieren“ und „Kontrast erhöhen“.",
            isOn: s.glassEffectsEnabled
        ) { [weak self] on in
            self?.state.updateSettings { $0.glassEffectsEnabled = on }
        }

        return makeSectionCard(title: "Darstellung", rows: [themeWrap, glassRow])
    }

    // MARK: - 3. Timer & Benachrichtigungen

    private func buildTimerAndNotificationsSection() -> NSView {
        let s = state.settings
        let ts = state.timerState
        var rows: [NSView] = []

        rows.append(makeStepperRow(title: "Fokus-Dauer", value: "\(ts.focusMinutes) Min.", onMinus: { [weak self] in
            guard let self = self else { return }
            self.state.setTimerDurations(focus: TimerEngine.stepDurationMinutes(current: ts.focusMinutes, direction: -1))
        }, onPlus: { [weak self] in
            guard let self = self else { return }
            self.state.setTimerDurations(focus: TimerEngine.stepDurationMinutes(current: ts.focusMinutes, direction: 1))
        }))

        rows.append(makeStepperRow(title: "Kurze Pause", value: "\(ts.shortBreakMinutes) Min.", onMinus: { [weak self] in
            guard let self = self else { return }
            self.state.setTimerDurations(shortBreak: TimerEngine.stepDurationMinutes(current: ts.shortBreakMinutes, direction: -1))
        }, onPlus: { [weak self] in
            guard let self = self else { return }
            self.state.setTimerDurations(shortBreak: TimerEngine.stepDurationMinutes(current: ts.shortBreakMinutes, direction: 1))
        }))

        rows.append(makeStepperRow(title: "Lange Pause (nach 4 Runden)", value: "\(ts.longBreakMinutes) Min.", onMinus: { [weak self] in
            guard let self = self else { return }
            self.state.setTimerDurations(longBreak: TimerEngine.stepDurationMinutes(current: ts.longBreakMinutes, direction: -1))
        }, onPlus: { [weak self] in
            guard let self = self else { return }
            self.state.setTimerDurations(longBreak: TimerEngine.stepDurationMinutes(current: ts.longBreakMinutes, direction: 1))
        }))

        rows.append(makeToggleRow(
            title: "Automatisch in Pause wechseln",
            subtitle: "Nach Fokus automatisch Kurze/Lange Pause vorbereiten (wird nie ungefragt gestartet).",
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
        rows.append(makeControlRow(title: "Tagesziel Fokuszeit", subtitle: "Fortschrittsbalken in Timer, Popover und Menüleiste", control: goalPop))

        rows.append(makeToggleRow(
            title: "Mitteilung bei Fokus-Ende",
            subtitle: "System-Benachrichtigung, wenn eine Fokus-Session abläuft.",
            isOn: s.notifications.notifyOnFocusEnd
        ) { [weak self] on in
            NotificationService.shared.requestAuthorizationIfNeeded()
            self?.state.updateSettings { $0.notifications.notifyOnFocusEnd = on }
        })

        rows.append(makeToggleRow(
            title: "Mitteilung bei Pausen-Ende",
            subtitle: "System-Benachrichtigung, wenn eine Pause vorbei ist.",
            isOn: s.notifications.notifyOnBreakEnd
        ) { [weak self] on in
            NotificationService.shared.requestAuthorizationIfNeeded()
            self?.state.updateSettings { $0.notifications.notifyOnBreakEnd = on }
        })

        rows.append(makeToggleRow(
            title: "Signalton abspielen",
            subtitle: "Kurzer Hinweiston bei Ablauf von Fokus oder Pause.",
            isOn: s.notifications.playSoundOnEnd
        ) { [weak self] on in
            self?.state.updateSettings { $0.notifications.playSoundOnEnd = on }
        })

        rows.append(makeToggleRow(
            title: "LaMetric-Webhook beim Tagesziel auslösen",
            subtitle: "Sendet nach Erreichen des Tagesziels einmalig POST /learned-time/lametric.",
            isOn: s.notifications.triggerLaMetricOnDailyGoal
        ) { [weak self] on in
            self?.state.updateSettings { $0.notifications.triggerLaMetricOnDailyGoal = on }
        })

        return makeSectionCard(title: "Timer & Benachrichtigungen", rows: rows)
    }

    // MARK: - 4. Tags & Projekte

    private func buildTagsSection() -> NSView {
        let p = state.palette
        var rows: [NSView] = []

        let newTagBtn = PillButton(title: "Neuer Tag", icon: VectorIcons.icon(.plus, size: 12), style: .primary) { [weak self] in
            self?.presentNewTagSheet()
        }
        newTagBtn.palette = p
        let newGroupBtn = PillButton(title: "Neues Projekt", icon: VectorIcons.icon(.plus, size: 12), style: .secondary) { [weak self] in
            self?.presentNewGroupSheet()
        }
        newGroupBtn.palette = p
        let btnRow = NSStackView(views: [newTagBtn, newGroupBtn, NSView()])
        btnRow.orientation = .horizontal
        btnRow.spacing = 8
        rows.append(btnRow)

        for tag in state.tags where !tag.isDeleted {
            let dot = ColorDotView(diameter: 10, color: NSColor.fromHex(tag.color) ?? p.accent)
            let groupName = state.tagGroups.first(where: { $0.id == tag.groupId })?.name ?? "Allgemein"
            let name = NSTextField(labelWithString: "\(tag.name)\(tag.isCompleted ? " (Abgeschlossen)" : "")")
            name.font = PomodoroTypography.bodyMedium
            name.textColor = tag.isCompleted ? p.muted : p.fg
            let meta = NSTextField(labelWithString: groupName)
            meta.font = PomodoroTypography.meta
            meta.textColor = p.muted

            let toggleBtn = PillButton(title: tag.isCompleted ? "Öffnen" : "Abschließen", style: .secondary) { [weak self] in
                var copy = tag
                copy.isCompleted.toggle()
                copy.completedAt = copy.isCompleted ? PomodoroDate.toLocalISOString() : nil
                self?.state.updateTag(copy)
            }
            toggleBtn.palette = p
            toggleBtn.isHidden = (tag.id == PomodoroConstants.generalTagID)

            let delBtn = PillButton(icon: VectorIcons.icon(.trash, size: 12), style: .danger) { [weak self] in
                self?.state.deleteTag(tag)
            }
            delBtn.palette = p
            delBtn.isHidden = (tag.id == PomodoroConstants.generalTagID)

            let row = NSStackView(views: [dot, name, meta, NSView(), toggleBtn, delBtn])
            row.orientation = .horizontal
            row.alignment = .centerY
            row.spacing = 8
            rows.append(row)
        }

        return makeSectionCard(title: "Tags & Projekte", rows: rows)
    }

    // MARK: - 5. Verbindung & Sync

    private func buildConnectionAndSyncSection() -> NSView {
        let p = state.palette
        let s = state.settings
        var rows: [NSView] = []

        backendField.stringValue = s.backendUrl
        backendField.placeholderString = "http://localhost:3000"
        backendField.widthAnchor.constraint(equalToConstant: 260).isActive = true
        let saveUrlBtn = PillButton(title: "Speichern", style: .secondary) { [weak self] in
            guard let self = self else { return }
            let clean = self.backendField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !clean.isEmpty else { return }
            self.state.updateSettings { $0.backendUrl = clean }
            self.state.postToast("Server-Adresse gespeichert")
        }
        saveUrlBtn.palette = p
        let urlControls = NSStackView(views: [backendField, saveUrlBtn])
        urlControls.spacing = 8
        rows.append(makeControlRow(title: "Backend-Adresse", subtitle: "Standard: http://localhost:3000", control: urlControls))

        userIdField.stringValue = state.userId ?? ""
        userIdField.placeholderString = "UUID (wird im macOS-Schlüsselbund gespeichert)"
        userIdField.widthAnchor.constraint(equalToConstant: 260).isActive = true
        let saveUidBtn = PillButton(title: "Setzen", style: .secondary) { [weak self] in
            guard let self = self else { return }
            switch self.state.setUserId(self.userIdField.stringValue) {
            case .success: break
            case .failure(let err): self.state.postToast(err.localizedDescription, isError: true)
            }
        }
        saveUidBtn.palette = p
        let genUidBtn = PillButton(title: "Neu", style: .subtle) { [weak self] in
            _ = self?.state.generateNewUserId()
        }
        genUidBtn.palette = p
        let copyUidBtn = PillButton(icon: VectorIcons.icon(.copy, size: 12), style: .subtle) { [weak self] in
            guard let uid = self?.state.userId, !uid.isEmpty else { return }
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(uid, forType: .string)
            self?.state.postToast("Benutzer-ID kopiert")
        }
        copyUidBtn.palette = p
        let uidControls = NSStackView(views: [userIdField, saveUidBtn, genUidBtn, copyUidBtn])
        uidControls.spacing = 6
        rows.append(makeControlRow(title: "Benutzer-ID (UUID)", subtitle: "Sicher im macOS-Schlüsselbund abgelegt", control: uidControls))

        rows.append(makeToggleRow(
            title: "Timer & Stoppuhr live synchronisieren",
            subtitle: "Gleicht laufende Timer & Stoppuhr alle 3 Sekunden über GET/PUT /timer/live ab.",
            isOn: s.liveTimerSyncEnabled
        ) { [weak self] on in
            self?.state.updateSettings { $0.liveTimerSyncEnabled = on }
        })

        let pendingCount = state.syncQueue.filter { $0.status != .synced }.count
        let syncBtn = PillButton(title: state.isSyncBusy ? "Synchronisiere…" : "Jetzt synchronisieren", icon: VectorIcons.icon(.sync, size: 13), style: .primary) { [weak self] in
            self?.state.syncNow()
        }
        syncBtn.palette = p
        syncBtn.isEnabled = !state.isSyncBusy
        let clearQBtn = PillButton(title: "Sync-Verlauf leeren", style: .subtle) { [weak self] in
            self?.state.clearSyncedQueue()
        }
        clearQBtn.palette = p
        let syncSubtitle = state.lastSyncError
            ?? (state.lastSyncDate.map { "Letzter Abgleich: \(PomodoroDate.formatTimeLabel($0)) · \(pendingCount) ausstehend" } ?? "Ausstehende Übertragungen: \(pendingCount)")
        rows.append(makeControlRow(title: "Synchronisierung", subtitle: syncSubtitle, control: NSStackView(views: [syncBtn, clearQBtn])))

        if !state.deletedSessions.isEmpty {
            let restoreBtn = PillButton(title: "Letzte wiederherstellen (\(state.deletedSessions.count))", icon: VectorIcons.icon(.restore, size: 12), style: .secondary) { [weak self] in
                if let first = self?.state.deletedSessions.first {
                    self?.state.restoreSession(first)
                }
            }
            restoreBtn.palette = p
            rows.append(makeControlRow(title: "Gelöschte Sessions", subtitle: "\(state.deletedSessions.count) Sessions im Papierkorb", control: restoreBtn))
        }

        return makeSectionCard(title: "Verbindung & Synchronisierung", rows: rows)
    }

    // MARK: - 6. Updates & Demo-Modus

    private func buildUpdatesAndDemoSection() -> NSView {
        let p = state.palette
        var rows: [NSView] = []

        rows.append(makeToggleRow(
            title: "Demo-Modus (erfundene Beispieldaten)",
            subtitle: "Testet alle Ansichten lokal im Arbeitsspeicher ohne Serververbindung oder Änderung eigener Daten.",
            isOn: state.isDemoMode
        ) { [weak self] on in
            self?.state.setDemoMode(on)
        })

        let checkBtn = PillButton(title: "Nach Updates suchen…", style: .secondary) {
            AppUpdater.shared.check()
        }
        checkBtn.palette = p
        checkBtn.isEnabled = AppUpdater.shared.isAvailable
        let updateSub = AppUpdater.shared.isAvailable
            ? "Sparkle 2.9.6 (signierte Updates für macOS 10.15 Catalina)"
            : "Im App-Bundle aus /Programme aktiv (aktuell ohne Update-Feed gestartet)."
        rows.append(makeControlRow(title: "App-Updates", subtitle: updateSub, control: checkBtn))

        return makeSectionCard(title: "Demo & Updates", rows: rows)
    }

    // MARK: - Reusable Setting Row Builders

    private func makeSectionCard(title: String, rows: [NSView]) -> NSView {
        let p = state.palette
        let wrap = NSStackView()
        wrap.orientation = .vertical
        wrap.alignment = .leading
        wrap.spacing = 8

        let heading = NSTextField(labelWithString: title)
        heading.font = PomodoroTypography.sectionTitle
        heading.textColor = p.sub
        wrap.addArrangedSubview(heading)

        let card = GlassCardView(cornerRadius: 14)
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
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -16),
            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 8),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -8)
        ])

        for (i, row) in rows.enumerated() {
            let padded = NSStackView(views: [row])
            padded.orientation = .horizontal
            padded.edgeInsets = NSEdgeInsets(top: 10, left: 0, bottom: 10, right: 0)
            stack.addArrangedSubview(padded)
            padded.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
            row.widthAnchor.constraint(equalTo: padded.widthAnchor).isActive = true

            if i < rows.count - 1 {
                let sep = NSView()
                sep.wantsLayer = true
                sep.layer?.backgroundColor = p.hairline.cgColor
                sep.translatesAutoresizingMaskIntoConstraints = false
                stack.addArrangedSubview(sep)
                sep.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
                sep.heightAnchor.constraint(equalToConstant: 1).isActive = true
            }
        }
        return wrap
    }

    private func makeToggleRow(title: String, subtitle: String, isOn: Bool, onChange: @escaping (Bool) -> Void) -> NSView {
        let toggle = ClosureCheckButton(isOn: isOn, onChange: onChange)
        return makeControlRow(title: title, subtitle: subtitle, control: toggle)
    }

    private func makeControlRow(title: String, subtitle: String, control: NSView) -> NSView {
        let p = state.palette
        let t = NSTextField(labelWithString: title)
        t.font = PomodoroTypography.bodyMedium
        t.textColor = p.fg
        let sub = NSTextField(wrappingLabelWithString: subtitle)
        sub.font = PomodoroTypography.meta
        sub.textColor = p.muted

        let left = NSStackView(views: [t, sub])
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
        minus.palette = p
        plus.palette = p
        let val = NSTextField(labelWithString: value)
        val.font = PomodoroTypography.bodyMedium
        val.textColor = p.fg
        val.alignment = .center
        val.widthAnchor.constraint(equalToConstant: 64).isActive = true
        let ctrl = NSStackView(views: [minus, val, plus])
        ctrl.orientation = .horizontal
        ctrl.alignment = .centerY
        ctrl.spacing = 6
        return makeControlRow(title: title, subtitle: "Unter 10 Min. in 1er-, darüber in 5er-Schritten", control: ctrl)
    }

    // MARK: - Actions & Sheets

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
        nameField.placeholderString = "z. B. Mathe, Lesen, Projekt…"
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

    @objc private func toggled() {
        onChange(state == .on)
    }
}
