import AppKit
import PomodoroCore

/// Interactive Menu Bar Popover providing one-click Timer & Stopwatch control,
/// assignment switching, daily goal progress, today's tasks, and quick-add capture.
final class MenuBarPopoverViewController: NSViewController {
    private enum ActiveTab {
        case timer
        case stopwatch
    }

    private let state: AppState
    var onOpenMainWindow: ((SidebarDestination?) -> Void)?
    var onClosePopover: (() -> Void)?

    private var activeTab: ActiveTab = .timer

    private let backdrop = AmbientBackdropView()
    private let tabSegmented = NSSegmentedControl(labels: ["Timer", "Stoppuhr"], trackingMode: .selectOne, target: nil, action: nil)
    private let syncBtn = PillButton(icon: VectorIcons.icon(.sync, size: 13), style: .subtle)
    private let openBtn = PillButton(icon: VectorIcons.icon(.openWindow, size: 13), style: .subtle)

    // Center focus card
    private let clockCard = GlassCardView(cornerRadius: 16)
    private let ringView = ProgressRingView()
    private let clockLabel = NSTextField(labelWithString: "25:00")
    private let phaseLabel = NSTextField(labelWithString: "Fokus · Runde 1/4")
    private let modeRow = NSStackView()
    private var modeButtons: [TimerMode: PillButton] = [:]

    private let primaryBtn = PillButton(title: "Start", icon: VectorIcons.icon(.play, size: 13), style: .primary)
    private let secondaryBtn = PillButton(title: "+5 Min.", style: .secondary)
    private let stopBtn = PillButton(title: "Beenden", icon: VectorIcons.icon(.stop, size: 11), style: .secondary)
    private let resetBtn = PillButton(icon: VectorIcons.icon(.reset, size: 12), style: .subtle)

    // Assignment row
    private let assignDot = ColorDotView(diameter: 8)
    private let assignPopup = NSPopUpButton(frame: .zero, pullsDown: false)
    private var assignEntries: [(taskId: String?, tagId: String)] = []

    // Daily goal bar
    private let todayLabel = NSTextField(labelWithString: "Heute: 0 Min.")
    private let streakLabel = NSTextField(labelWithString: "")
    private let goalTrack = NSView()
    private let goalFill = NSView()
    private var goalFillWidth: NSLayoutConstraint?

    // Today's tasks + quick add
    private let tasksHeading = NSTextField(labelWithString: "Heute fällig")
    private let tasksListStack = NSStackView()
    private let quickAddField = NSTextField()

    // Footer
    private let openWindowFooterBtn = PillButton(title: "Hauptfenster", style: .subtle)
    private let settingsFooterBtn = PillButton(title: "Einstellungen", style: .subtle)
    private let quitFooterBtn = PillButton(title: "Beenden", style: .subtle)

    init(state: AppState) {
        self.state = state
        super.init(nibName: nil, bundle: nil)
        preferredContentSize = NSSize(width: 344, height: 508)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func loadView() {
        backdrop.frame = NSRect(x: 0, y: 0, width: 344, height: 508)
        self.view = backdrop
        setupUI()
        bindNotifications()
        syncActiveTabToRunningState()
        refresh()
    }

    private func bindNotifications() {
        let nc = NotificationCenter.default
        nc.addObserver(self, selector: #selector(handleUpdate), name: .pomodoroDataDidChange, object: state)
        nc.addObserver(self, selector: #selector(handleUpdate), name: .pomodoroTickDidFire, object: state)
        nc.addObserver(self, selector: #selector(handleUpdate), name: .pomodoroThemeDidChange, object: state)
    }

    func syncActiveTabToRunningState() {
        if state.timerState.status == .idle && state.stopwatchState.status == .running {
            activeTab = .stopwatch
        } else if state.timerState.status != .idle {
            activeTab = .timer
        }
        tabSegmented.selectedSegment = (activeTab == .timer) ? 0 : 1
    }

    private func setupUI() {
        tabSegmented.selectedSegment = 0
        tabSegmented.target = self
        tabSegmented.action = #selector(tabChanged)

        syncBtn.toolTip = "Jetzt synchronisieren"
        syncBtn.onClick = { [weak self] in self?.state.syncNow() }
        openBtn.toolTip = "Hauptfenster öffnen"
        openBtn.onClick = { [weak self] in
            self?.onClosePopover?()
            self?.onOpenMainWindow?(nil)
        }

        let topBar = NSStackView(views: [tabSegmented, NSView(), syncBtn, openBtn])
        topBar.orientation = .horizontal
        topBar.alignment = .centerY
        topBar.spacing = 6

        // Clock card
        clockCard.translatesAutoresizingMaskIntoConstraints = false
        let ringHost = NSView()
        ringHost.translatesAutoresizingMaskIntoConstraints = false
        ringView.translatesAutoresizingMaskIntoConstraints = false
        ringView.lineWidth = 6
        ringHost.addSubview(ringView)

        clockLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 32, weight: .light)
        clockLabel.alignment = .center
        phaseLabel.font = PomodoroTypography.micro
        phaseLabel.alignment = .center

        let ringCenter = NSStackView(views: [clockLabel, phaseLabel])
        ringCenter.orientation = .vertical
        ringCenter.alignment = .centerX
        ringCenter.spacing = 2
        ringCenter.translatesAutoresizingMaskIntoConstraints = false
        ringHost.addSubview(ringCenter)

        NSLayoutConstraint.activate([
            ringHost.widthAnchor.constraint(equalToConstant: 152),
            ringHost.heightAnchor.constraint(equalToConstant: 152),
            ringView.centerXAnchor.constraint(equalTo: ringHost.centerXAnchor),
            ringView.centerYAnchor.constraint(equalTo: ringHost.centerYAnchor),
            ringView.widthAnchor.constraint(equalToConstant: 148),
            ringView.heightAnchor.constraint(equalToConstant: 148),
            ringCenter.centerXAnchor.constraint(equalTo: ringHost.centerXAnchor),
            ringCenter.centerYAnchor.constraint(equalTo: ringHost.centerYAnchor)
        ])

        modeRow.orientation = .horizontal
        modeRow.alignment = .centerY
        modeRow.spacing = 6
        for mode in TimerMode.allCases {
            let short = mode == .focus ? "Fokus" : (mode == .shortBreak ? "Kurz" : "Lang")
            let btn = PillButton(title: short, style: .subtle) { [weak self] in
                self?.state.setTimerMode(mode)
            }
            btn.cornerRadius = 8
            modeButtons[mode] = btn
            modeRow.addArrangedSubview(btn)
        }

        primaryBtn.cornerRadius = 10
        primaryBtn.onClick = { [weak self] in self?.handlePrimaryAction() }
        secondaryBtn.cornerRadius = 10
        secondaryBtn.onClick = { [weak self] in self?.handleSecondaryAction() }
        stopBtn.cornerRadius = 10
        stopBtn.onClick = { [weak self] in self?.handleStopAction() }
        resetBtn.cornerRadius = 10
        resetBtn.toolTip = "Zurücksetzen"
        resetBtn.onClick = { [weak self] in self?.state.resetTimer() }

        let btnRow = NSStackView(views: [primaryBtn, secondaryBtn, stopBtn, resetBtn])
        btnRow.orientation = .horizontal
        btnRow.alignment = .centerY
        btnRow.spacing = 6

        assignPopup.controlSize = .small
        assignPopup.font = PomodoroTypography.meta
        assignPopup.target = self
        assignPopup.action = #selector(assignmentChanged)

        let assignRow = NSStackView(views: [assignDot, assignPopup])
        assignRow.orientation = .horizontal
        assignRow.alignment = .centerY
        assignRow.spacing = 6

        let cardInner = NSStackView(views: [ringHost, modeRow, btnRow, assignRow])
        cardInner.orientation = .vertical
        cardInner.alignment = .centerX
        cardInner.spacing = 10
        cardInner.translatesAutoresizingMaskIntoConstraints = false
        clockCard.addSubview(cardInner)

        NSLayoutConstraint.activate([
            cardInner.leadingAnchor.constraint(equalTo: clockCard.leadingAnchor, constant: 12),
            cardInner.trailingAnchor.constraint(equalTo: clockCard.trailingAnchor, constant: -12),
            cardInner.topAnchor.constraint(equalTo: clockCard.topAnchor, constant: 10),
            cardInner.bottomAnchor.constraint(equalTo: clockCard.bottomAnchor, constant: -10),
            assignRow.widthAnchor.constraint(equalTo: cardInner.widthAnchor)
        ])

        // Today goal bar
        todayLabel.font = PomodoroTypography.meta
        streakLabel.font = PomodoroTypography.micro
        let goalHeader = NSStackView(views: [todayLabel, NSView(), streakLabel])
        goalHeader.orientation = .horizontal
        goalHeader.alignment = .centerY

        goalTrack.wantsLayer = true
        goalTrack.layer?.cornerRadius = 2.5
        goalTrack.translatesAutoresizingMaskIntoConstraints = false
        goalFill.wantsLayer = true
        goalFill.layer?.cornerRadius = 2.5
        goalFill.translatesAutoresizingMaskIntoConstraints = false
        goalTrack.addSubview(goalFill)
        let gw = goalFill.widthAnchor.constraint(equalTo: goalTrack.widthAnchor, multiplier: 0.01)
        goalFillWidth = gw
        NSLayoutConstraint.activate([
            goalTrack.heightAnchor.constraint(equalToConstant: 5),
            goalFill.leadingAnchor.constraint(equalTo: goalTrack.leadingAnchor),
            goalFill.topAnchor.constraint(equalTo: goalTrack.topAnchor),
            goalFill.bottomAnchor.constraint(equalTo: goalTrack.bottomAnchor),
            gw
        ])

        // Tasks quick section
        tasksHeading.font = PomodoroTypography.micro
        tasksListStack.orientation = .vertical
        tasksListStack.alignment = .leading
        tasksListStack.spacing = 4

        quickAddField.placeholderString = "+ Aufgabe für heute hinzufügen (Enter)…"
        quickAddField.font = PomodoroTypography.meta
        quickAddField.controlSize = .small
        quickAddField.target = self
        quickAddField.action = #selector(quickAddSubmitted)

        // Footer
        openWindowFooterBtn.onClick = { [weak self] in
            self?.onClosePopover?()
            self?.onOpenMainWindow?(nil)
        }
        settingsFooterBtn.onClick = { [weak self] in
            self?.onClosePopover?()
            self?.onOpenMainWindow?(.settings)
        }
        quitFooterBtn.onClick = {
            NSApp.terminate(nil)
        }
        let footerRow = NSStackView(views: [openWindowFooterBtn, settingsFooterBtn, NSView(), quitFooterBtn])
        footerRow.orientation = .horizontal
        footerRow.alignment = .centerY
        footerRow.spacing = 4

        let rootStack = NSStackView(views: [
            topBar, clockCard, goalHeader, goalTrack, tasksHeading, tasksListStack, quickAddField, NSView(), footerRow
        ])
        rootStack.orientation = .vertical
        rootStack.alignment = .leading
        rootStack.spacing = 8
        rootStack.translatesAutoresizingMaskIntoConstraints = false
        backdrop.addSubview(rootStack)

        NSLayoutConstraint.activate([
            rootStack.leadingAnchor.constraint(equalTo: backdrop.leadingAnchor, constant: 14),
            rootStack.trailingAnchor.constraint(equalTo: backdrop.trailingAnchor, constant: -14),
            rootStack.topAnchor.constraint(equalTo: backdrop.topAnchor, constant: 12),
            rootStack.bottomAnchor.constraint(equalTo: backdrop.bottomAnchor, constant: -10),
            topBar.widthAnchor.constraint(equalTo: rootStack.widthAnchor),
            clockCard.widthAnchor.constraint(equalTo: rootStack.widthAnchor),
            goalHeader.widthAnchor.constraint(equalTo: rootStack.widthAnchor),
            goalTrack.widthAnchor.constraint(equalTo: rootStack.widthAnchor),
            tasksListStack.widthAnchor.constraint(equalTo: rootStack.widthAnchor),
            quickAddField.widthAnchor.constraint(equalTo: rootStack.widthAnchor),
            footerRow.widthAnchor.constraint(equalTo: rootStack.widthAnchor)
        ])
    }

    @objc private func handleUpdate() {
        refresh()
    }

    func refresh() {
        let p = state.palette
        backdrop.palette = p
        clockCard.palette = p
        clockCard.isGlassEnabled = state.settings.glassEffectsEnabled

        for btn in [syncBtn, openBtn, primaryBtn, secondaryBtn, stopBtn, resetBtn, openWindowFooterBtn, settingsFooterBtn, quitFooterBtn] {
            btn.palette = p
        }

        clockLabel.textColor = p.fg
        phaseLabel.textColor = p.muted
        todayLabel.textColor = p.sub
        streakLabel.textColor = p.accent
        tasksHeading.textColor = p.muted

        if activeTab == .timer {
            let ts = state.timerState
            let rem = TimerEngine.remainingSeconds(for: ts)
            let prog = TimerEngine.progress(for: ts)
            let round = TimerEngine.cycleRound(mode: ts.activeMode, completedFocusCountInCycle: ts.completedFocusCountInCycle)

            clockLabel.stringValue = PomodoroDate.formatDurationClock(rem)
            phaseLabel.stringValue = "\(ts.activeMode.shortLabel) · Runde \(round)/\(PomodoroConstants.focusCycleLength)"
            ringView.trackColor = p.track
            ringView.ringColor = ts.activeMode == .focus ? p.accent : p.success
            ringView.progress = ts.status == .idle ? 0 : prog

            modeRow.isHidden = (ts.status != .idle)
            for (mode, btn) in modeButtons {
                btn.palette = p
                btn.style = (mode == ts.activeMode) ? .primary : .subtle
            }

            switch ts.status {
            case .idle:
                primaryBtn.titleText = "Start"
                primaryBtn.icon = VectorIcons.icon(.play, size: 12)
                primaryBtn.style = .primary
                secondaryBtn.isHidden = true
                stopBtn.isHidden = true
                resetBtn.isHidden = true
            case .running:
                primaryBtn.titleText = "Pause"
                primaryBtn.icon = VectorIcons.icon(.pause, size: 12)
                primaryBtn.style = .accent
                secondaryBtn.isHidden = false
                secondaryBtn.titleText = "+5"
                stopBtn.isHidden = false
                stopBtn.titleText = ts.activeMode == .focus ? "Fertig" : "Überspr."
                resetBtn.isHidden = false
            case .paused:
                primaryBtn.titleText = "Weiter"
                primaryBtn.icon = VectorIcons.icon(.play, size: 12)
                primaryBtn.style = .primary
                secondaryBtn.isHidden = false
                secondaryBtn.titleText = "+5"
                stopBtn.isHidden = false
                stopBtn.titleText = ts.activeMode == .focus ? "Fertig" : "Überspr."
                resetBtn.isHidden = false
            }
        } else {
            let sw = state.stopwatchState
            let activeSec = StopwatchEngine.totalActiveSeconds(sw)
            let breakSec = StopwatchEngine.totalBreakSeconds(sw)
            clockLabel.stringValue = PomodoroDate.formatElapsedClock(activeSec)
            phaseLabel.stringValue = sw.status == .idle
                ? "Stoppuhr bereit"
                : (sw.phase == .active ? "Aktiv · Pause \(PomodoroDate.formatElapsedClock(breakSec))" : "Pause · \(PomodoroDate.formatElapsedClock(breakSec))")
            ringView.trackColor = p.track
            ringView.ringColor = sw.phase == .active ? p.success : p.warning
            ringView.progress = sw.status == .running ? Double(activeSec % 60) / 60.0 : 0
            modeRow.isHidden = true
            resetBtn.isHidden = true

            if sw.status == .idle {
                primaryBtn.titleText = "Start"
                primaryBtn.icon = VectorIcons.icon(.play, size: 12)
                primaryBtn.style = .primary
                secondaryBtn.isHidden = true
                stopBtn.isHidden = true
            } else {
                primaryBtn.titleText = sw.phase == .active ? "Pause" : "Weiter"
                primaryBtn.icon = VectorIcons.icon(sw.phase == .active ? .pause : .play, size: 12)
                primaryBtn.style = .secondary
                secondaryBtn.isHidden = true
                stopBtn.isHidden = false
                stopBtn.titleText = "Speichern"
            }
        }

        refreshAssignmentPopup()
        refreshTodayGoal()
        refreshQuickTasks()
    }

    private func refreshAssignmentPopup() {
        let p = state.palette
        let selectedTaskId = activeTab == .timer ? state.timerState.selectedTaskId : state.stopwatchState.selectedTaskId
        let selectedTagId = activeTab == .timer ? state.timerState.selectedTagId : state.stopwatchState.selectedTagId
        assignDot.dotColor = state.tag(by: selectedTagId).flatMap { NSColor.fromHex($0.color) } ?? p.accent

        assignPopup.removeAllItems()
        assignEntries = []

        for tag in state.activeTags {
            assignEntries.append((nil, tag.id))
            assignPopup.addItem(withTitle: "Tag: \(tag.name)")
        }
        let open = state.todayOpenTasks()
        for t in open {
            assignEntries.append((t.id, t.tagId))
            let tagName = state.tag(by: t.tagId)?.name ?? "Allgemein"
            assignPopup.addItem(withTitle: "Aufgabe: \(t.title) (\(tagName))")
        }

        if let tid = selectedTaskId, let idx = assignEntries.firstIndex(where: { $0.taskId == tid }) {
            assignPopup.selectItem(at: idx)
        } else if let idx = assignEntries.firstIndex(where: { $0.taskId == nil && $0.tagId == selectedTagId }) {
            assignPopup.selectItem(at: idx)
        }
    }

    private func refreshTodayGoal() {
        let p = state.palette
        let todayMin = state.todayFocusMinutes()
        let streak = state.currentStreak()
        streakLabel.stringValue = streak > 0 ? "\(streak)d Serie" : ""

        if let goalH = state.settings.notifications.dailyFocusGoalHours, goalH > 0 {
            let goalMin = Int((goalH * 60).rounded())
            todayLabel.stringValue = "Heute: \(PomodoroDate.formatMinutesLong(todayMin)) / \(PomodoroDate.formatMinutesLong(goalMin))"
            goalTrack.isHidden = false
            goalTrack.layer?.backgroundColor = p.track.cgColor
            goalFill.layer?.backgroundColor = (todayMin >= goalMin ? p.success : p.accent).cgColor
            let frac = CGFloat(min(1.0, max(0.02, Double(todayMin) / Double(max(1, goalMin)))))
            goalFillWidth?.isActive = false
            let next = goalFill.widthAnchor.constraint(equalTo: goalTrack.widthAnchor, multiplier: frac)
            next.isActive = true
            goalFillWidth = next
        } else {
            todayLabel.stringValue = "Heute: \(PomodoroDate.formatMinutesLong(todayMin))"
            goalTrack.isHidden = true
        }
    }

    private func refreshQuickTasks() {
        let p = state.palette
        tasksListStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        let due = Array(state.todayOpenTasks().prefix(4))
        tasksHeading.stringValue = due.isEmpty ? "Heute fällig · Alles erledigt!" : "Heute fällig (\(state.todayOpenTasks().count))"

        for task in due {
            let check = PillButton(icon: VectorIcons.icon(.circle, size: 12), style: .subtle) { [weak self] in
                self?.state.toggleTaskCompletion(task)
            }
            check.palette = p
            check.widthAnchor.constraint(equalToConstant: 24).isActive = true
            check.heightAnchor.constraint(equalToConstant: 24).isActive = true

            let dot = ColorDotView(diameter: 7, color: state.tag(by: task.tagId).flatMap { NSColor.fromHex($0.color) } ?? p.accent)
            let lbl = NSTextField(labelWithString: task.title)
            lbl.font = PomodoroTypography.meta
            lbl.textColor = p.fg
            lbl.lineBreakMode = .byTruncatingTail

            let play = PillButton(icon: VectorIcons.icon(.play, size: 10), style: .secondary) { [weak self] in
                self?.state.startFocusOnTask(task.id)
                self?.activeTab = .timer
                self?.tabSegmented.selectedSegment = 0
                self?.refresh()
            }
            play.palette = p
            play.toolTip = "Fokus auf diese Aufgabe starten"
            play.widthAnchor.constraint(equalToConstant: 26).isActive = true
            play.heightAnchor.constraint(equalToConstant: 24).isActive = true

            let row = NSStackView(views: [check, dot, lbl, NSView(), play])
            row.orientation = .horizontal
            row.alignment = .centerY
            row.spacing = 6
            tasksListStack.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: tasksListStack.widthAnchor).isActive = true
        }
    }

    // MARK: - Actions

    @objc private func tabChanged() {
        activeTab = (tabSegmented.selectedSegment == 1) ? .stopwatch : .timer
        refresh()
    }

    private func handlePrimaryAction() {
        if activeTab == .timer {
            state.startOrToggleTimer()
        } else {
            if state.stopwatchState.status == .idle {
                state.startStopwatch()
            } else {
                state.switchStopwatchPhase()
            }
        }
    }

    private func handleSecondaryAction() {
        if activeTab == .timer {
            state.extendTimer(minutes: 5)
        }
    }

    private func handleStopAction() {
        if activeTab == .timer {
            state.finishTimerNow(saveFocus: true)
        } else {
            state.stopStopwatch()
        }
    }

    @objc private func assignmentChanged() {
        let idx = assignPopup.indexOfSelectedItem
        guard idx >= 0 && idx < assignEntries.count else { return }
        let entry = assignEntries[idx]
        if activeTab == .timer {
            if let tid = entry.taskId {
                state.selectTimerTask(tid)
            } else {
                state.selectTimerTag(entry.tagId)
            }
        } else {
            if let tid = entry.taskId {
                state.selectStopwatchTask(tid)
            } else {
                state.selectStopwatchTag(entry.tagId)
            }
        }
    }

    @objc private func quickAddSubmitted() {
        let text = quickAddField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        state.createTask(title: text, date: PomodoroDate.todayDateKey(), tagId: state.timerState.selectedTagId)
        quickAddField.stringValue = ""
    }
}
