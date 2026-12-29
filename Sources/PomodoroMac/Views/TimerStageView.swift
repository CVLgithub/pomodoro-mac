import AppKit
import PomodoroCore

/// Circular progress ring drawn cleanly with CoreGraphics (100% Catalina safe).
final class ProgressRingView: NSView {
    var progress: Double = 0 { didSet { needsDisplay = true } }
    var trackColor: NSColor = NSColor.labelColor.withAlphaComponent(0.15) { didSet { needsDisplay = true } }
    var ringColor: NSColor = NSColor.systemRed { didSet { needsDisplay = true } }
    var lineWidth: CGFloat = 10 { didSet { needsDisplay = true } }

    override func draw(_ dirtyRect: NSRect) {
        let side = min(bounds.width, bounds.height)
        let radius = max(1, (side - lineWidth) / 2.0 - 2)
        let center = NSPoint(x: bounds.midX, y: bounds.midY)

        let track = NSBezierPath()
        track.appendArc(withCenter: center, radius: radius, startAngle: 0, endAngle: 360)
        track.lineWidth = lineWidth
        trackColor.setStroke()
        track.stroke()

        let clamped = min(1.0, max(0.0, progress))
        if clamped > 0.002 {
            let arc = NSBezierPath()
            arc.appendArc(withCenter: center, radius: radius, startAngle: 90, endAngle: 90 - CGFloat(clamped * 360.0), clockwise: true)
            arc.lineWidth = lineWidth
            arc.lineCapStyle = .round
            ringColor.setStroke()
            arc.stroke()
        }
    }
}

/// Main Pomodoro Timer screen with circular ring, mode/duration controls, task/tag assignment, and today goal bar.
final class TimerStageView: NSView {
    private let state: AppState
    private let scrollView = NSScrollView()
    private let contentStack = NSStackView()

    // Today capsule
    private let todayCard = GlassCardView(cornerRadius: 14)
    private let todayTitleLabel = NSTextField(labelWithString: "Heute")
    private let todayValueLabel = NSTextField(labelWithString: "0 Min.")
    private let streakLabel = NSTextField(labelWithString: "")
    private let goalBarTrack = NSView()
    private let goalBarFill = NSView()
    private var goalFillWidthConstraint: NSLayoutConstraint?

    // Main timer card
    private let stageCard = GlassCardView(cornerRadius: 22)
    private let modeSegmented = NSSegmentedControl(labels: ["Fokus", "Kurze Pause", "Lange Pause"], trackingMode: .selectOne, target: nil, action: nil)
    private let ringView = ProgressRingView()
    private let clockLabel = NSTextField(labelWithString: "25:00")
    private let phaseSubLabel = NSTextField(labelWithString: "Fokus · Runde 1 von 4")
    private let cycleDotsStack = NSStackView()
    private var cycleDots: [NSView] = []

    // Duration stepper row (shown while idle)
    private let durationRow = NSStackView()
    private let minusBtn = PillButton(icon: VectorIcons.icon(.minus, size: 14), style: .secondary)
    private let durationInfoLabel = NSTextField(labelWithString: "25 Min.")
    private let plusBtn = PillButton(icon: VectorIcons.icon(.plus, size: 14), style: .secondary)

    // Controls
    private let primaryButton = PillButton(title: "Start", icon: VectorIcons.icon(.play, size: 15), style: .primary)
    private let extendButton = PillButton(title: "+5 Min.", style: .secondary)
    private let finishButton = PillButton(title: "Beenden", icon: VectorIcons.icon(.stop, size: 13), style: .secondary)
    private let resetButton = PillButton(title: "Zurücksetzen", icon: VectorIcons.icon(.reset, size: 14), style: .subtle)

    // Assignment card
    private let assignCard = GlassCardView(cornerRadius: 16)
    private let assignDot = ColorDotView(diameter: 10)
    private let assignHeading = NSTextField(labelWithString: "Zuordnung")
    private let taskPopup = NSPopUpButton(frame: .zero, pullsDown: false)
    private let tagPopup = NSPopUpButton(frame: .zero, pullsDown: false)

    private var taskPopupIds: [String?] = []
    private var tagPopupIds: [String] = []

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
        contentStack.alignment = .centerX
        contentStack.spacing = 18
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        docView.addSubview(contentStack)

        NSLayoutConstraint.activate([
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor),

            docView.widthAnchor.constraint(equalTo: scrollView.widthAnchor),
            contentStack.topAnchor.constraint(equalTo: docView.topAnchor, constant: 24),
            contentStack.bottomAnchor.constraint(equalTo: docView.bottomAnchor, constant: -28),
            contentStack.centerXAnchor.constraint(equalTo: docView.centerXAnchor),
            contentStack.widthAnchor.constraint(lessThanOrEqualToConstant: 560),
            contentStack.leadingAnchor.constraint(greaterThanOrEqualTo: docView.leadingAnchor, constant: 24),
            contentStack.trailingAnchor.constraint(lessThanOrEqualTo: docView.trailingAnchor, constant: -24)
        ])

        buildTodayCard()
        buildStageCard()
        buildAssignmentCard()
    }

    private func buildTodayCard() {
        todayCard.translatesAutoresizingMaskIntoConstraints = false
        contentStack.addArrangedSubview(todayCard)

        todayTitleLabel.font = PomodoroTypography.meta
        todayValueLabel.font = PomodoroTypography.cardTitle
        streakLabel.font = PomodoroTypography.meta

        let topRow = NSStackView(views: [todayTitleLabel, todayValueLabel, NSView(), streakLabel])
        topRow.orientation = .horizontal
        topRow.alignment = .centerY
        topRow.spacing = 8

        goalBarTrack.wantsLayer = true
        goalBarTrack.layer?.cornerRadius = 3
        goalBarTrack.translatesAutoresizingMaskIntoConstraints = false
        goalBarFill.wantsLayer = true
        goalBarFill.layer?.cornerRadius = 3
        goalBarFill.translatesAutoresizingMaskIntoConstraints = false
        goalBarTrack.addSubview(goalBarFill)

        let fillWidth = goalBarFill.widthAnchor.constraint(equalTo: goalBarTrack.widthAnchor, multiplier: 0.001)
        self.goalFillWidthConstraint = fillWidth

        let stack = NSStackView(views: [topRow, goalBarTrack])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        todayCard.addSubview(stack)

        NSLayoutConstraint.activate([
            todayCard.widthAnchor.constraint(equalToConstant: 520),
            stack.leadingAnchor.constraint(equalTo: todayCard.leadingAnchor, constant: 18),
            stack.trailingAnchor.constraint(equalTo: todayCard.trailingAnchor, constant: -18),
            stack.topAnchor.constraint(equalTo: todayCard.topAnchor, constant: 14),
            stack.bottomAnchor.constraint(equalTo: todayCard.bottomAnchor, constant: -14),
            topRow.widthAnchor.constraint(equalTo: stack.widthAnchor),
            goalBarTrack.widthAnchor.constraint(equalTo: stack.widthAnchor),
            goalBarTrack.heightAnchor.constraint(equalToConstant: 6),
            goalBarFill.leadingAnchor.constraint(equalTo: goalBarTrack.leadingAnchor),
            goalBarFill.topAnchor.constraint(equalTo: goalBarTrack.topAnchor),
            goalBarFill.bottomAnchor.constraint(equalTo: goalBarTrack.bottomAnchor),
            fillWidth
        ])
    }

    private func buildStageCard() {
        stageCard.translatesAutoresizingMaskIntoConstraints = false
        contentStack.addArrangedSubview(stageCard)

        modeSegmented.segmentStyle = .rounded
        modeSegmented.target = self
        modeSegmented.action = #selector(modeChanged)
        modeSegmented.translatesAutoresizingMaskIntoConstraints = false

        // Ring container
        let ringBox = NSView()
        ringBox.translatesAutoresizingMaskIntoConstraints = false
        ringView.translatesAutoresizingMaskIntoConstraints = false
        ringView.lineWidth = 10
        ringBox.addSubview(ringView)

        clockLabel.font = PomodoroTypography.heroClock
        clockLabel.alignment = .center
        clockLabel.translatesAutoresizingMaskIntoConstraints = false

        phaseSubLabel.font = PomodoroTypography.meta
        phaseSubLabel.alignment = .center
        phaseSubLabel.translatesAutoresizingMaskIntoConstraints = false

        cycleDotsStack.orientation = .horizontal
        cycleDotsStack.spacing = 7
        cycleDotsStack.alignment = .centerY
        cycleDotsStack.translatesAutoresizingMaskIntoConstraints = false
        for _ in 0..<PomodoroConstants.focusCycleLength {
            let dot = NSView()
            dot.wantsLayer = true
            dot.layer?.cornerRadius = 4
            dot.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                dot.widthAnchor.constraint(equalToConstant: 8),
                dot.heightAnchor.constraint(equalToConstant: 8)
            ])
            cycleDots.append(dot)
            cycleDotsStack.addArrangedSubview(dot)
        }

        let centerStack = NSStackView(views: [clockLabel, phaseSubLabel, cycleDotsStack])
        centerStack.orientation = .vertical
        centerStack.alignment = .centerX
        centerStack.spacing = 6
        centerStack.translatesAutoresizingMaskIntoConstraints = false
        ringBox.addSubview(centerStack)

        NSLayoutConstraint.activate([
            ringBox.widthAnchor.constraint(equalToConstant: 268),
            ringBox.heightAnchor.constraint(equalToConstant: 268),
            ringView.leadingAnchor.constraint(equalTo: ringBox.leadingAnchor),
            ringView.trailingAnchor.constraint(equalTo: ringBox.trailingAnchor),
            ringView.topAnchor.constraint(equalTo: ringBox.topAnchor),
            ringView.bottomAnchor.constraint(equalTo: ringBox.bottomAnchor),
            centerStack.centerXAnchor.constraint(equalTo: ringBox.centerXAnchor),
            centerStack.centerYAnchor.constraint(equalTo: ringBox.centerYAnchor)
        ])

        // Duration steppers
        minusBtn.cornerRadius = 16
        plusBtn.cornerRadius = 16
        minusBtn.onClick = { [weak self] in self?.stepDuration(-1) }
        plusBtn.onClick = { [weak self] in self?.stepDuration(1) }
        durationInfoLabel.font = PomodoroTypography.bodyMedium
        durationInfoLabel.alignment = .center

        durationRow.orientation = .horizontal
        durationRow.alignment = .centerY
        durationRow.spacing = 12
        durationRow.addArrangedSubview(minusBtn)
        durationRow.addArrangedSubview(durationInfoLabel)
        durationRow.addArrangedSubview(plusBtn)

        NSLayoutConstraint.activate([
            minusBtn.widthAnchor.constraint(equalToConstant: 34),
            minusBtn.heightAnchor.constraint(equalToConstant: 34),
            plusBtn.widthAnchor.constraint(equalToConstant: 34),
            plusBtn.heightAnchor.constraint(equalToConstant: 34),
            durationInfoLabel.widthAnchor.constraint(greaterThanOrEqualToConstant: 72)
        ])

        // Action buttons
        primaryButton.cornerRadius = 14
        primaryButton.onClick = { [weak self] in self?.state.startOrToggleTimer() }

        extendButton.cornerRadius = 12
        extendButton.onClick = { [weak self] in self?.state.extendTimer(minutes: 5) }

        finishButton.cornerRadius = 12
        finishButton.onClick = { [weak self] in self?.handleFinishTapped() }

        resetButton.cornerRadius = 10
        resetButton.onClick = { [weak self] in self?.state.resetTimer() }

        let controlsRow = NSStackView(views: [primaryButton, extendButton, finishButton])
        controlsRow.orientation = .horizontal
        controlsRow.alignment = .centerY
        controlsRow.spacing = 10

        NSLayoutConstraint.activate([
            primaryButton.heightAnchor.constraint(equalToConstant: 42),
            primaryButton.widthAnchor.constraint(greaterThanOrEqualToConstant: 140),
            extendButton.heightAnchor.constraint(equalToConstant: 42),
            finishButton.heightAnchor.constraint(equalToConstant: 42)
        ])

        let stageStack = NSStackView(views: [modeSegmented, ringBox, durationRow, controlsRow, resetButton])
        stageStack.orientation = .vertical
        stageStack.alignment = .centerX
        stageStack.spacing = 16
        stageStack.translatesAutoresizingMaskIntoConstraints = false
        stageCard.addSubview(stageStack)

        NSLayoutConstraint.activate([
            stageCard.widthAnchor.constraint(equalToConstant: 520),
            stageStack.leadingAnchor.constraint(equalTo: stageCard.leadingAnchor, constant: 24),
            stageStack.trailingAnchor.constraint(equalTo: stageCard.trailingAnchor, constant: -24),
            stageStack.topAnchor.constraint(equalTo: stageCard.topAnchor, constant: 22),
            stageStack.bottomAnchor.constraint(equalTo: stageCard.bottomAnchor, constant: -22)
        ])
    }

    private func buildAssignmentCard() {
        assignCard.translatesAutoresizingMaskIntoConstraints = false
        contentStack.addArrangedSubview(assignCard)

        assignHeading.font = PomodoroTypography.cardTitle
        let headerRow = NSStackView(views: [assignDot, assignHeading, NSView()])
        headerRow.orientation = .horizontal
        headerRow.alignment = .centerY
        headerRow.spacing = 8

        let taskLbl = NSTextField(labelWithString: "Aufgabe")
        taskLbl.font = PomodoroTypography.meta
        taskLbl.setContentHuggingPriority(.required, for: .horizontal)
        taskPopup.target = self
        taskPopup.action = #selector(taskPopupChanged)

        let tagLbl = NSTextField(labelWithString: "Tag")
        tagLbl.font = PomodoroTypography.meta
        tagLbl.setContentHuggingPriority(.required, for: .horizontal)
        tagPopup.target = self
        tagPopup.action = #selector(tagPopupChanged)

        let row1 = NSStackView(views: [taskLbl, taskPopup])
        row1.orientation = .horizontal
        row1.alignment = .centerY
        row1.spacing = 12

        let row2 = NSStackView(views: [tagLbl, tagPopup])
        row2.orientation = .horizontal
        row2.alignment = .centerY
        row2.spacing = 12

        let stack = NSStackView(views: [headerRow, row1, row2])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        assignCard.addSubview(stack)

        NSLayoutConstraint.activate([
            assignCard.widthAnchor.constraint(equalToConstant: 520),
            stack.leadingAnchor.constraint(equalTo: assignCard.leadingAnchor, constant: 18),
            stack.trailingAnchor.constraint(equalTo: assignCard.trailingAnchor, constant: -18),
            stack.topAnchor.constraint(equalTo: assignCard.topAnchor, constant: 16),
            stack.bottomAnchor.constraint(equalTo: assignCard.bottomAnchor, constant: -16),
            row1.widthAnchor.constraint(equalTo: stack.widthAnchor),
            row2.widthAnchor.constraint(equalTo: stack.widthAnchor),
            taskLbl.widthAnchor.constraint(equalToConstant: 68),
            tagLbl.widthAnchor.constraint(equalToConstant: 68)
        ])
    }

    // MARK: - Refresh

    func refresh() {
        let p = state.palette
        let glass = state.settings.glassEffectsEnabled

        for card in [todayCard, stageCard, assignCard] {
            card.palette = p
            card.isGlassEnabled = glass
        }
        for btn in [minusBtn, plusBtn, primaryButton, extendButton, finishButton, resetButton] {
            btn.palette = p
        }

        // Today capsule
        let todayMins = state.todayFocusMinutes()
        todayTitleLabel.textColor = p.muted
        todayValueLabel.textColor = p.fg
        let goalHours = state.settings.notifications.dailyFocusGoalHours
        if let goal = goalHours, goal > 0 {
            let goalMin = Int((goal * 60).rounded())
            todayValueLabel.stringValue = "\(PomodoroDate.formatMinutesLong(todayMins)) / \(PomodoroDate.formatMinutesLong(goalMin))"
            let frac = CGFloat(min(1.0, max(0.01, Double(todayMins) / Double(max(1, goalMin)))))
            goalBarTrack.isHidden = false
            goalBarTrack.layer?.backgroundColor = p.track.cgColor
            goalBarFill.layer?.backgroundColor = (todayMins >= goalMin ? p.success : p.accent).cgColor
            if let old = goalFillWidthConstraint { old.isActive = false }
            let nextC = goalBarFill.widthAnchor.constraint(equalTo: goalBarTrack.widthAnchor, multiplier: frac)
            nextC.isActive = true
            goalFillWidthConstraint = nextC
        } else {
            todayValueLabel.stringValue = PomodoroDate.formatMinutesLong(todayMins)
            goalBarTrack.isHidden = true
        }

        let streak = state.currentStreak()
        streakLabel.stringValue = streak > 0 ? "Serie: \(streak) \(streak == 1 ? "Tag" : "Tage")" : ""
        streakLabel.textColor = p.sub

        // Timer display
        let ts = state.timerState
        modeSegmented.selectedSegment = TimerMode.allCases.firstIndex(of: ts.activeMode) ?? 0
        modeSegmented.isEnabled = (ts.status == .idle)

        let remaining = TimerEngine.remainingSeconds(for: ts)
        let progress = TimerEngine.progress(for: ts)
        clockLabel.stringValue = PomodoroDate.formatDurationClock(remaining)
        clockLabel.textColor = p.fg

        let round = TimerEngine.cycleRound(mode: ts.activeMode, completedFocusCountInCycle: ts.completedFocusCountInCycle)
        let statusSuffix: String
        switch ts.status {
        case .idle: statusSuffix = "Bereit"
        case .running: statusSuffix = "Läuft"
        case .paused: statusSuffix = "Pausiert"
        }
        phaseSubLabel.stringValue = "\(ts.activeMode.label) · Runde \(round) von \(PomodoroConstants.focusCycleLength) · \(statusSuffix)"
        phaseSubLabel.textColor = p.muted

        ringView.trackColor = p.track
        ringView.ringColor = ts.activeMode == .focus ? p.accent : p.success
        ringView.progress = ts.status == .idle ? 0 : progress

        for (idx, dot) in cycleDots.enumerated() {
            let filled = idx < ts.completedFocusCountInCycle || (ts.activeMode == .longBreak && ts.completedFocusCountInCycle == 0)
            let isCurrent = ts.activeMode == .focus && idx == ts.completedFocusCountInCycle
            if filled {
                dot.layer?.backgroundColor = p.accent.cgColor
            } else if isCurrent {
                dot.layer?.backgroundColor = p.fg.withAlphaComponent(0.55).cgColor
            } else {
                dot.layer?.backgroundColor = p.track.cgColor
            }
        }

        // Duration stepper
        durationRow.isHidden = (ts.status != .idle)
        let currentMins: Int
        switch ts.activeMode {
        case .focus: currentMins = ts.focusMinutes
        case .shortBreak: currentMins = ts.shortBreakMinutes
        case .longBreak: currentMins = ts.longBreakMinutes
        }
        durationInfoLabel.stringValue = "\(currentMins) Min."
        durationInfoLabel.textColor = p.sub

        // Controls
        switch ts.status {
        case .idle:
            primaryButton.titleText = "Start"
            primaryButton.icon = VectorIcons.icon(.play, size: 15)
            primaryButton.style = .primary
            extendButton.isHidden = true
            finishButton.isHidden = true
            resetButton.isHidden = true
        case .running:
            primaryButton.titleText = "Pause"
            primaryButton.icon = VectorIcons.icon(.pause, size: 15)
            primaryButton.style = .accent
            extendButton.isHidden = false
            finishButton.isHidden = false
            finishButton.titleText = ts.activeMode == .focus ? "Beenden" : "Überspringen"
            finishButton.icon = VectorIcons.icon(ts.activeMode == .focus ? .stop : .skip, size: 13)
            resetButton.isHidden = false
        case .paused:
            primaryButton.titleText = "Weiter"
            primaryButton.icon = VectorIcons.icon(.play, size: 15)
            primaryButton.style = .primary
            extendButton.isHidden = false
            finishButton.isHidden = false
            finishButton.titleText = ts.activeMode == .focus ? "Beenden" : "Überspringen"
            finishButton.icon = VectorIcons.icon(ts.activeMode == .focus ? .stop : .skip, size: 13)
            resetButton.isHidden = false
        }

        // Assignment popups
        assignHeading.textColor = p.fg
        let activeTag = state.tag(by: ts.selectedTagId)
        assignDot.dotColor = activeTag.flatMap { NSColor.fromHex($0.color) } ?? p.accent
        reloadAssignmentPopups()
    }

    private func reloadAssignmentPopups() {
        let ts = state.timerState

        // Tasks popup
        taskPopup.removeAllItems()
        taskPopupIds = [nil]
        taskPopup.addItem(withTitle: "Freie Session (ohne Aufgabe)")
        let openTasks = state.tasks.filter { !$0.isDeleted && !$0.isCompleted }
        for task in openTasks {
            taskPopupIds.append(task.id)
            let tagName = state.tag(by: task.tagId)?.name ?? "Allgemein"
            taskPopup.addItem(withTitle: "\(task.title) · \(tagName)")
        }
        if let selId = ts.selectedTaskId, let idx = taskPopupIds.firstIndex(of: selId) {
            taskPopup.selectItem(at: idx)
        } else {
            taskPopup.selectItem(at: 0)
        }

        // Tags popup
        tagPopup.removeAllItems()
        tagPopupIds = []
        for tag in state.activeTags {
            tagPopupIds.append(tag.id)
            tagPopup.addItem(withTitle: tag.name)
        }
        if let idx = tagPopupIds.firstIndex(of: ts.selectedTagId) {
            tagPopup.selectItem(at: idx)
        }
        tagPopup.isEnabled = (ts.selectedTaskId == nil)
    }

    // MARK: - Actions

    @objc private func modeChanged() {
        let idx = modeSegmented.selectedSegment
        guard idx >= 0 && idx < TimerMode.allCases.count else { return }
        state.setTimerMode(TimerMode.allCases[idx])
    }

    private func stepDuration(_ direction: Int) {
        let ts = state.timerState
        switch ts.activeMode {
        case .focus:
            state.setTimerDurations(focus: TimerEngine.stepDurationMinutes(current: ts.focusMinutes, direction: direction))
        case .shortBreak:
            state.setTimerDurations(shortBreak: TimerEngine.stepDurationMinutes(current: ts.shortBreakMinutes, direction: direction))
        case .longBreak:
            state.setTimerDurations(longBreak: TimerEngine.stepDurationMinutes(current: ts.longBreakMinutes, direction: direction))
        }
    }

    private func handleFinishTapped() {
        let ts = state.timerState
        guard ts.activeMode == .focus else {
            state.finishTimerNow(saveFocus: false)
            return
        }
        let elapsed = TimerEngine.elapsedSeconds(for: ts)
        if elapsed < PomodoroConstants.minRecordedSeconds {
            state.finishTimerNow(saveFocus: true)
            return
        }
        let alert = NSAlert()
        alert.messageText = "Fokus-Session vorzeitig beenden?"
        let mins = max(1, Int((Double(elapsed) / 60.0).rounded()))
        alert.informativeText = "Bisher erfasste Fokuszeit: \(PomodoroDate.formatMinutesLong(mins))."
        alert.addButton(withTitle: "Speichern")
        alert.addButton(withTitle: "Verwerfen")
        alert.addButton(withTitle: "Abbrechen")
        if let win = window {
            alert.beginSheetModal(for: win) { [weak self] response in
                if response == .alertFirstButtonReturn {
                    self?.state.finishTimerNow(saveFocus: true)
                } else if response == .alertSecondButtonReturn {
                    self?.state.finishTimerNow(saveFocus: false)
                }
            }
        } else {
            state.finishTimerNow(saveFocus: true)
        }
    }

    @objc private func taskPopupChanged() {
        let idx = taskPopup.indexOfSelectedItem
        guard idx >= 0 && idx < taskPopupIds.count else { return }
        state.selectTimerTask(taskPopupIds[idx])
    }

    @objc private func tagPopupChanged() {
        let idx = tagPopup.indexOfSelectedItem
        guard idx >= 0 && idx < tagPopupIds.count else { return }
        state.selectTimerTag(tagPopupIds[idx])
    }
}

final class FlippedClipContentView: NSView {
    override var isFlipped: Bool { true }
}
