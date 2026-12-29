import AppKit
import PomodoroCore

/// Web App-styled Menu Bar Popover (`348×508`) with monochrome high-contrast controls,
/// big bold tabular clock + horizontal progress track, `Glass(radius: 26)` dock,
/// `TodayCapsule` progress bar, today's tasks with one-click focus launch, and inline quick-add.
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
    private let tabSegmented = WebSegmentedControl(labels: ["Timer", "Stoppuhr"])
    private let syncBtn = PillButton(icon: VectorIcons.icon(.sync, size: 14), style: .secondary)
    private let openBtn = PillButton(icon: VectorIcons.icon(.openWindow, size: 14), style: .secondary)

    // Hero clock + horizontal progress track (matching Web App SessionStage!)
    private let clockLabel = NSTextField(labelWithString: "25:00")
    private let trackView = NSView()
    private let trackFill = NSView()
    private var trackFillWidth: NSLayoutConstraint?
    private let phaseLabel = NSTextField(labelWithString: "Fokus · Runde 1 von 4")
    private let modeRow = NSStackView()
    private var modeButtons: [TimerMode: PillButton] = [:]

    // Bottom-style glass dock for assignment & controls
    private let dockCard = GlassCardView(cornerRadius: 26)
    private let assignRow = AssignmentRowButton()
    private let stopBtn = PillButton(icon: VectorIcons.icon(.stop, size: 14), style: .secondary)
    private let primaryBtn = PillButton(title: "Start", icon: VectorIcons.icon(.play, size: 14), style: .primary)
    private let plusFiveBtn = PillButton(title: "+5", style: .secondary)

    // Today goal strip
    private let todayLabel = NSTextField(labelWithString: "Heute 0 Min.")
    private let streakLabel = NSTextField(labelWithString: "")
    private let goalTrack = NSView()
    private let goalFill = NSView()
    private var goalFillWidth: NSLayoutConstraint?

    // Today's tasks glass card + inline quick add
    private let tasksHeading = NSTextField(labelWithString: "Heute fällig")
    private let tasksCard = GlassCardView(cornerRadius: 22)
    private let tasksListStack = NSStackView()
    private let quickAddField = NSTextField()

    // Footer
    private let openWindowFooterBtn = PillButton(title: "Hauptfenster", style: .subtle)
    private let settingsFooterBtn = PillButton(title: "Einstellungen", style: .subtle)
    private let quitFooterBtn = PillButton(title: "Beenden", style: .subtle)

    init(state: AppState) {
        self.state = state
        super.init(nibName: nil, bundle: nil)
        preferredContentSize = NSSize(width: 348, height: 508)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func loadView() {
        backdrop.frame = NSRect(x: 0, y: 0, width: 348, height: 508)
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
        tabSegmented.selectedIndex = (activeTab == .timer) ? 0 : 1
    }

    private func setupUI() {
        tabSegmented.onSelect = { [weak self] idx in
            self?.activeTab = (idx == 1) ? .stopwatch : .timer
            self?.refresh()
        }

        syncBtn.cornerRadius = 18
        syncBtn.toolTip = "Jetzt synchronisieren"
        syncBtn.onClick = { [weak self] in self?.state.syncNow() }
        openBtn.cornerRadius = 18
        openBtn.toolTip = "Hauptfenster öffnen"
        openBtn.onClick = { [weak self] in
            self?.onClosePopover?()
            self?.onOpenMainWindow?(nil)
        }
        NSLayoutConstraint.activate([
            syncBtn.widthAnchor.constraint(equalToConstant: 36),
            syncBtn.heightAnchor.constraint(equalToConstant: 36),
            openBtn.widthAnchor.constraint(equalToConstant: 36),
            openBtn.heightAnchor.constraint(equalToConstant: 36)
        ])

        let topBar = NSStackView(views: [tabSegmented, syncBtn, openBtn])
        topBar.orientation = .horizontal
        topBar.alignment = .centerY
        topBar.distribution = .fill
        topBar.spacing = 6

        // Hero clock
        clockLabel.alignment = .center
        trackView.wantsLayer = true
        trackView.layer?.cornerRadius = 2.5
        trackView.translatesAutoresizingMaskIntoConstraints = false
        trackFill.wantsLayer = true
        trackFill.layer?.cornerRadius = 2.5
        trackFill.translatesAutoresizingMaskIntoConstraints = false
        trackView.addSubview(trackFill)
        let tfw = trackFill.widthAnchor.constraint(equalTo: trackView.widthAnchor, multiplier: 0.01)
        trackFillWidth = tfw
        NSLayoutConstraint.activate([
            trackView.widthAnchor.constraint(equalToConstant: 190),
            trackView.heightAnchor.constraint(equalToConstant: 5),
            trackFill.leadingAnchor.constraint(equalTo: trackView.leadingAnchor),
            trackFill.topAnchor.constraint(equalTo: trackView.topAnchor),
            trackFill.bottomAnchor.constraint(equalTo: trackView.bottomAnchor),
            tfw
        ])

        phaseLabel.font = PomodoroTypography.meta
        phaseLabel.alignment = .center

        modeRow.orientation = .horizontal
        modeRow.alignment = .centerY
        modeRow.spacing = 6
        for mode in TimerMode.allCases {
            let short = mode == .focus ? "Fokus" : (mode == .shortBreak ? "Kurz" : "Lang")
            let btn = PillButton(title: short, style: .subtle) { [weak self] in
                self?.state.setTimerMode(mode)
            }
            btn.cornerRadius = 14
            btn.font = PomodoroTypography.metaBold
            modeButtons[mode] = btn
            modeRow.addArrangedSubview(btn)
        }

        let heroStack = NSStackView(views: [clockLabel, trackView, phaseLabel, modeRow])
        heroStack.orientation = .vertical
        heroStack.alignment = .centerX
        heroStack.spacing = 6

        // Dock card (`Glass(radius: 26)`)
        dockCard.translatesAutoresizingMaskIntoConstraints = false
        assignRow.onClick = { [weak self] anchor in self?.presentAssignmentMenu(from: anchor) }

        stopBtn.cornerRadius = 21
        stopBtn.onClick = { [weak self] in self?.handleStopAction() }
        primaryBtn.cornerRadius = 21
        primaryBtn.font = NSFont.systemFont(ofSize: 15, weight: .bold)
        primaryBtn.allowsHorizontalExpansion = true
        primaryBtn.onClick = { [weak self] in self?.handlePrimaryAction() }
        plusFiveBtn.cornerRadius = 21
        plusFiveBtn.font = NSFont.systemFont(ofSize: 13.5, weight: .bold)
        plusFiveBtn.onClick = { [weak self] in self?.state.extendTimer(minutes: 5) }

        NSLayoutConstraint.activate([
            stopBtn.widthAnchor.constraint(equalToConstant: 42),
            stopBtn.heightAnchor.constraint(equalToConstant: 42),
            primaryBtn.heightAnchor.constraint(equalToConstant: 42),
            plusFiveBtn.widthAnchor.constraint(equalToConstant: 46),
            plusFiveBtn.heightAnchor.constraint(equalToConstant: 42)
        ])

        let ctrlRow = NSStackView(views: [stopBtn, primaryBtn, plusFiveBtn])
        ctrlRow.orientation = .horizontal
        ctrlRow.alignment = .centerY
        ctrlRow.distribution = .fill
        ctrlRow.spacing = 6

        let dockInner = NSStackView(views: [assignRow, ctrlRow])
        dockInner.orientation = .vertical
        dockInner.alignment = .leading
        dockInner.spacing = 6
        dockInner.translatesAutoresizingMaskIntoConstraints = false
        dockCard.addSubview(dockInner)
        NSLayoutConstraint.activate([
            dockInner.leadingAnchor.constraint(equalTo: dockCard.leadingAnchor, constant: 8),
            dockInner.trailingAnchor.constraint(equalTo: dockCard.trailingAnchor, constant: -8),
            dockInner.topAnchor.constraint(equalTo: dockCard.topAnchor, constant: 8),
            dockInner.bottomAnchor.constraint(equalTo: dockCard.bottomAnchor, constant: -8),
            assignRow.widthAnchor.constraint(equalTo: dockInner.widthAnchor),
            ctrlRow.widthAnchor.constraint(equalTo: dockInner.widthAnchor)
        ])

        // Today goal bar
        todayLabel.font = PomodoroTypography.metaBold
        streakLabel.font = PomodoroTypography.metaBold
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

        // Tasks glass card
        tasksHeading.font = PomodoroTypography.sectionTitle
        tasksCard.translatesAutoresizingMaskIntoConstraints = false
        tasksListStack.orientation = .vertical
        tasksListStack.alignment = .leading
        tasksListStack.spacing = 0
        tasksListStack.translatesAutoresizingMaskIntoConstraints = false

        quickAddField.isBordered = false
        quickAddField.drawsBackground = false
        quickAddField.focusRingType = .none
        quickAddField.placeholderString = "+ Aufgabe für heute (Enter)…"
        quickAddField.font = PomodoroTypography.meta
        quickAddField.target = self
        quickAddField.action = #selector(quickAddSubmitted)

        let tasksWrap = NSStackView(views: [tasksListStack, quickAddField])
        tasksWrap.orientation = .vertical
        tasksWrap.alignment = .leading
        tasksWrap.spacing = 6
        tasksWrap.translatesAutoresizingMaskIntoConstraints = false
        tasksCard.addSubview(tasksWrap)
        NSLayoutConstraint.activate([
            tasksWrap.leadingAnchor.constraint(equalTo: tasksCard.leadingAnchor, constant: 12),
            tasksWrap.trailingAnchor.constraint(equalTo: tasksCard.trailingAnchor, constant: -10),
            tasksWrap.topAnchor.constraint(equalTo: tasksCard.topAnchor, constant: 8),
            tasksWrap.bottomAnchor.constraint(equalTo: tasksCard.bottomAnchor, constant: -8),
            tasksListStack.widthAnchor.constraint(equalTo: tasksWrap.widthAnchor),
            quickAddField.widthAnchor.constraint(equalTo: tasksWrap.widthAnchor)
        ])

        // Footer
        openWindowFooterBtn.font = PomodoroTypography.metaBold
        settingsFooterBtn.font = PomodoroTypography.metaBold
        quitFooterBtn.font = PomodoroTypography.metaBold
        openWindowFooterBtn.onClick = { [weak self] in
            self?.onClosePopover?()
            self?.onOpenMainWindow?(nil)
        }
        settingsFooterBtn.onClick = { [weak self] in
            self?.onClosePopover?()
            self?.onOpenMainWindow?(.settings)
        }
        quitFooterBtn.onClick = { NSApp.terminate(nil) }
        let footerRow = NSStackView(views: [openWindowFooterBtn, settingsFooterBtn, NSView(), quitFooterBtn])
        footerRow.orientation = .horizontal
        footerRow.alignment = .centerY
        footerRow.spacing = 4

        let root = NSStackView(views: [
            topBar, heroStack, dockCard, goalHeader, goalTrack, tasksHeading, tasksCard, NSView(), footerRow
        ])
        root.orientation = .vertical
        root.alignment = .leading
        root.spacing = 8
        root.translatesAutoresizingMaskIntoConstraints = false
        backdrop.addSubview(root)

        NSLayoutConstraint.activate([
            root.leadingAnchor.constraint(equalTo: backdrop.leadingAnchor, constant: 14),
            root.trailingAnchor.constraint(equalTo: backdrop.trailingAnchor, constant: -14),
            root.topAnchor.constraint(equalTo: backdrop.topAnchor, constant: 12),
            root.bottomAnchor.constraint(equalTo: backdrop.bottomAnchor, constant: -10),
            topBar.widthAnchor.constraint(equalTo: root.widthAnchor),
            heroStack.widthAnchor.constraint(equalTo: root.widthAnchor),
            dockCard.widthAnchor.constraint(equalTo: root.widthAnchor),
            goalHeader.widthAnchor.constraint(equalTo: root.widthAnchor),
            goalTrack.widthAnchor.constraint(equalTo: root.widthAnchor),
            tasksCard.widthAnchor.constraint(equalTo: root.widthAnchor),
            footerRow.widthAnchor.constraint(equalTo: root.widthAnchor)
        ])
    }

    @objc private func handleUpdate() {
        refresh()
    }

    func refresh() {
        let p = state.palette
        let glass = state.settings.glassEffectsEnabled

        backdrop.palette = p
        tabSegmented.palette = p
        tabSegmented.isGlassEnabled = glass
        dockCard.palette = p
        dockCard.isGlassEnabled = glass
        tasksCard.palette = p
        tasksCard.isGlassEnabled = glass
        quickAddField.textColor = p.fg

        for btn in [syncBtn, openBtn, stopBtn, primaryBtn, plusFiveBtn, openWindowFooterBtn, settingsFooterBtn, quitFooterBtn] {
            btn.palette = p
        }

        phaseLabel.textColor = p.sub
        todayLabel.textColor = p.fg
        streakLabel.textColor = p.sub
        tasksHeading.textColor = p.sub

        if activeTab == .timer {
            let ts = state.timerState
            let rem = TimerEngine.remainingSeconds(for: ts)
            let prog = TimerEngine.progress(for: ts)
            let round = TimerEngine.cycleRound(mode: ts.activeMode, completedFocusCountInCycle: ts.completedFocusCountInCycle)
            let clockText = PomodoroDate.formatDurationClock(rem)

            clockLabel.attributedStringValue = NSAttributedString(string: clockText, attributes: [
                .font: PomodoroTypography.popoverClock,
                .foregroundColor: p.fg,
                .kern: -2.4
            ])
            phaseLabel.stringValue = "\(ts.activeMode.label) · Runde \(round) von \(PomodoroConstants.focusCycleLength)"

            trackView.isHidden = false
            trackView.layer?.backgroundColor = p.track.cgColor
            trackFill.layer?.backgroundColor = p.fg.cgColor
            trackFillWidth?.isActive = false
            let nf = trackFill.widthAnchor.constraint(equalTo: trackView.widthAnchor, multiplier: CGFloat(max(0.001, prog)))
            nf.isActive = true
            trackFillWidth = nf

            modeRow.isHidden = (ts.status != .idle)
            for (mode, btn) in modeButtons {
                btn.palette = p
                btn.style = (mode == ts.activeMode) ? .primary : .subtle
            }

            let isIdle = (ts.status == .idle)
            stopBtn.isHidden = isIdle
            stopBtn.icon = VectorIcons.icon(ts.activeMode == .focus ? .stop : .skip, size: 14)
            plusFiveBtn.isHidden = isIdle

            switch ts.status {
            case .idle:
                primaryBtn.titleText = "Start"
                primaryBtn.icon = VectorIcons.icon(.play, size: 14)
            case .running:
                primaryBtn.titleText = "Pause"
                primaryBtn.icon = VectorIcons.icon(.pause, size: 14)
            case .paused:
                primaryBtn.titleText = "Weiter"
                primaryBtn.icon = VectorIcons.icon(.play, size: 14)
            }

            let task = state.task(by: ts.selectedTaskId)
            let tag = state.tag(by: task?.tagId ?? ts.selectedTagId)
            assignRow.update(
                title: task?.title ?? PomodoroConstants.freeSessionTitle,
                tagName: tag?.name,
                dotColor: tag.flatMap { NSColor.fromHex($0.color) } ?? p.muted,
                palette: p
            )
        } else {
            let sw = state.stopwatchState
            let activeSec = StopwatchEngine.totalActiveSeconds(sw)
            let breakSec = StopwatchEngine.totalBreakSeconds(sw)
            let shown = (sw.status == .running && sw.phase == .break) ? breakSec : activeSec

            clockLabel.attributedStringValue = NSAttributedString(string: PomodoroDate.formatElapsedClock(shown), attributes: [
                .font: PomodoroTypography.popoverClock,
                .foregroundColor: p.fg,
                .kern: -2.4
            ])
            phaseLabel.stringValue = sw.status == .idle
                ? "Stoppuhr bereit"
                : (sw.phase == .active ? "Aktiv · Pause \(PomodoroDate.formatElapsedClock(breakSec))" : "Pause · Aktiv \(PomodoroDate.formatElapsedClock(activeSec))")
            trackView.isHidden = true
            modeRow.isHidden = true
            plusFiveBtn.isHidden = true

            let isRunning = (sw.status == .running)
            stopBtn.isHidden = !isRunning
            stopBtn.icon = VectorIcons.icon(.stop, size: 14)
            if !isRunning {
                primaryBtn.titleText = "Start"
                primaryBtn.icon = VectorIcons.icon(.play, size: 14)
            } else {
                primaryBtn.titleText = sw.phase == .active ? "Pause" : "Weiter"
                primaryBtn.icon = VectorIcons.icon(sw.phase == .active ? .pause : .play, size: 14)
            }

            let task = state.task(by: sw.selectedTaskId)
            let tag = state.tag(by: task?.tagId ?? sw.selectedTagId)
            assignRow.update(
                title: task?.title ?? PomodoroConstants.freeSessionTitle,
                tagName: tag?.name,
                dotColor: tag.flatMap { NSColor.fromHex($0.color) } ?? p.muted,
                palette: p
            )
        }

        // Daily goal progress
        let todayMin = state.todayFocusMinutes()
        let streak = state.currentStreak()
        streakLabel.stringValue = streak > 0 ? "\(streak) Tage in Folge" : ""

        if let goalH = state.settings.notifications.dailyFocusGoalHours, goalH > 0 {
            let goalMin = Int((goalH * 60).rounded())
            todayLabel.stringValue = "Heute \(PomodoroDate.formatHoursClock(todayMin)) / \(PomodoroDate.formatHoursClock(goalMin))"
            goalTrack.isHidden = false
            goalTrack.layer?.backgroundColor = p.track.cgColor
            goalFill.layer?.backgroundColor = (todayMin >= goalMin ? p.success : p.fg).cgColor
            let frac = CGFloat(min(1.0, max(0.02, Double(todayMin) / Double(max(1, goalMin)))))
            goalFillWidth?.isActive = false
            let next = goalFill.widthAnchor.constraint(equalTo: goalTrack.widthAnchor, multiplier: frac)
            next.isActive = true
            goalFillWidth = next
        } else {
            todayLabel.stringValue = "Heute \(PomodoroDate.formatMinutesLong(todayMin))"
            goalTrack.isHidden = true
        }

        // Today's due tasks
        tasksListStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        let due = Array(state.todayOpenTasks().prefix(3))
        tasksHeading.stringValue = due.isEmpty ? "Heute fällig · Alles erledigt" : "Heute fällig · \(state.todayOpenTasks().count)"

        for (idx, task) in due.enumerated() {
            if idx > 0 {
                let sep = NSView()
                sep.wantsLayer = true
                sep.layer?.backgroundColor = p.hairline.cgColor
                sep.translatesAutoresizingMaskIntoConstraints = false
                tasksListStack.addArrangedSubview(sep)
                sep.widthAnchor.constraint(equalTo: tasksListStack.widthAnchor).isActive = true
                sep.heightAnchor.constraint(equalToConstant: 1).isActive = true
            }
            let check = PillButton(icon: VectorIcons.icon(.circle, size: 13), style: .subtle) { [weak self] in
                self?.state.toggleTaskCompletion(task)
            }
            check.palette = p
            check.cornerRadius = 12
            check.widthAnchor.constraint(equalToConstant: 24).isActive = true
            check.heightAnchor.constraint(equalToConstant: 24).isActive = true

            let dot = ColorDotView(diameter: 7, color: state.tag(by: task.tagId).flatMap { NSColor.fromHex($0.color) } ?? p.muted)
            let lbl = NSTextField(labelWithString: task.title)
            lbl.font = PomodoroTypography.metaBold
            lbl.textColor = p.fg
            lbl.lineBreakMode = .byTruncatingTail

            let play = PillButton(icon: VectorIcons.icon(.play, size: 10), style: .secondary) { [weak self] in
                self?.state.startFocusOnTask(task.id)
                self?.activeTab = .timer
                self?.tabSegmented.selectedIndex = 0
                self?.refresh()
            }
            play.palette = p
            play.cornerRadius = 12
            play.toolTip = "Fokus auf diese Aufgabe starten"
            play.widthAnchor.constraint(equalToConstant: 24).isActive = true
            play.heightAnchor.constraint(equalToConstant: 24).isActive = true

            let row = NSStackView(views: [check, dot, lbl, NSView(), play])
            row.orientation = .horizontal
            row.alignment = .centerY
            row.spacing = 6
            row.edgeInsets = NSEdgeInsets(top: 5, left: 0, bottom: 5, right: 0)
            tasksListStack.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: tasksListStack.widthAnchor).isActive = true
        }
    }

    // MARK: - Actions

    private func handlePrimaryAction() {
        if activeTab == .timer {
            state.startOrToggleTimer()
        } else if state.stopwatchState.status == .idle {
            state.startStopwatch()
        } else {
            state.switchStopwatchPhase()
        }
    }

    private func handleStopAction() {
        if activeTab == .timer {
            state.finishTimerNow(saveFocus: true)
        } else {
            state.stopStopwatch()
        }
    }

    private func presentAssignmentMenu(from anchor: NSView) {
        let selTaskId = activeTab == .timer ? state.timerState.selectedTaskId : state.stopwatchState.selectedTaskId
        let selTagId = activeTab == .timer ? state.timerState.selectedTagId : state.stopwatchState.selectedTagId

        let tagItems = state.activeTags.map { tag -> NSMenuItem in
            let item = CommandItem("Freie Session · \(tag.name)") { [weak self] in
                if self?.activeTab == .timer { self?.state.selectTimerTag(tag.id) }
                else { self?.state.selectStopwatchTag(tag.id) }
            }
            item.setChecked(selTaskId == nil && selTagId == tag.id)
            return item
        }
        let openTasks = state.todayOpenTasks()
        let taskItems = openTasks.prefix(10).map { task -> NSMenuItem in
            let item = CommandItem(task.title) { [weak self] in
                if self?.activeTab == .timer { self?.state.selectTimerTask(task.id) }
                else { self?.state.selectStopwatchTask(task.id) }
            }
            item.setChecked(selTaskId == task.id)
            return item
        }
        let menu = NSMenu(title: "Zuordnung", groups: [
            [.note("Freie Session")] + tagItems,
            openTasks.isEmpty ? [] : ([.note("Heute fällig")] + taskItems)
        ])
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: anchor.bounds.height + 4), in: anchor)
    }

    @objc private func quickAddSubmitted() {
        let text = quickAddField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        state.createTask(title: text, date: PomodoroDate.todayDateKey(), tagId: state.timerState.selectedTagId)
        quickAddField.stringValue = ""
    }
}
