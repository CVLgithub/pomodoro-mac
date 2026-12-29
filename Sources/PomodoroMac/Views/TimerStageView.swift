import AppKit
import PomodoroCore

/// Reusable circular progress ring (still used in compact places like MenuBarPopover if desired).
final class ProgressRingView: NSView {
    var progress: Double = 0 { didSet { needsDisplay = true } }
    var trackColor: NSColor = NSColor.labelColor.withAlphaComponent(0.15) { didSet { needsDisplay = true } }
    var ringColor: NSColor = NSColor.labelColor { didSet { needsDisplay = true } }
    var lineWidth: CGFloat = 6 { didSet { needsDisplay = true } }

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

/// Web App `AssignmentRow`: `minHeight: 60`, `radius: 28`, `glassInner` fill, 12px colored dot,
/// bold 17pt task/session title, 13pt tag subtitle, trailing chevron. Clicking pops up the assignment menu.
final class AssignmentRowButton: NSControl {
    private let dot = ColorDotView(diameter: 12)
    private let titleLabel = NSTextField(labelWithString: PomodoroConstants.freeSessionTitle)
    private let subtitleLabel = NSTextField(labelWithString: PomodoroConstants.generalTagName)
    private let chevronView = NSImageView()
    private var isHovered = false
    private var tracking: NSTrackingArea?

    var palette: PomodoroPalette = .palette(for: .nebel) { didSet { applyStyle() } }
    var onClick: ((NSView) -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true
        layer?.cornerRadius = 28

        titleLabel.font = NSFont.systemFont(ofSize: 17, weight: .semibold)
        titleLabel.lineBreakMode = .byTruncatingTail
        subtitleLabel.font = NSFont.systemFont(ofSize: 13, weight: .regular)
        subtitleLabel.lineBreakMode = .byTruncatingTail

        let textStack = NSStackView(views: [titleLabel, subtitleLabel])
        textStack.orientation = .vertical
        textStack.alignment = .leading
        textStack.spacing = 1

        chevronView.image = VectorIcons.icon(.chevronRight, size: 15)
        chevronView.imageScaling = .scaleNone
        chevronView.setContentHuggingPriority(.required, for: .horizontal)

        let row = NSStackView(views: [dot, textStack, NSView(), chevronView])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 12
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(greaterThanOrEqualToConstant: 60),
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            row.topAnchor.constraint(equalTo: topAnchor, constant: 8),
            row.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -8)
        ])
        setAccessibilityRole(.button)
        applyStyle()
    }

    required init?(coder: NSCoder) { fatalError() }

    func update(title: String, tagName: String?, dotColor: NSColor, palette: PomodoroPalette) {
        self.palette = palette
        titleLabel.stringValue = title
        subtitleLabel.stringValue = tagName ?? ""
        subtitleLabel.isHidden = (tagName ?? "").isEmpty
        dot.dotColor = dotColor
        applyStyle()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = tracking { removeTrackingArea(existing) }
        let area = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self, userInfo: nil)
        addTrackingArea(area)
        tracking = area
    }

    override func mouseEntered(with event: NSEvent) { isHovered = true; applyStyle() }
    override func mouseExited(with event: NSEvent) { isHovered = false; applyStyle() }
    override func mouseUp(with event: NSEvent) {
        if bounds.contains(convert(event.locationInWindow, from: nil)) {
            onClick?(self)
        }
    }

    private func applyStyle() {
        let alphaBoost: CGFloat = isHovered ? (palette.isDark ? 0.16 : 0.72) : (palette.isDark ? 0.09 : 0.55)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer?.backgroundColor = NSColor(white: 1.0, alpha: alphaBoost).cgColor
        CATransaction.commit()
        titleLabel.textColor = palette.fg
        subtitleLabel.textColor = palette.sub
        chevronView.contentTintColor = palette.sub
    }
}

/// Web App Timer screen (`app/(tabs)/timer.tsx` + `SessionStage.tsx`):
/// - Header: Mode capsule (`Fokus ⌄`) on left, cycle dots + `2 von 4` capsule on right
/// - Center: Huge bold tabular clock (`25:00`), 250px horizontal progress track, tabular end-time & duration detail
/// - Bottom glass dock (`radius: 38`): `AssignmentRow` + `ControlRow` (`■` / `Pause` / `+5`)
final class TimerStageView: NSView {
    private let state: AppState

    // Header capsules
    private let modeCapsule = GlassCardView(cornerRadius: 22)
    private let modeCapsuleButton = PillButton(title: "Fokus", icon: nil, style: .subtle)
    private let modeChevron = NSImageView()

    private let roundCapsule = GlassCardView(cornerRadius: 22)
    private let dotsStack = NSStackView()
    private var roundDots: [NSView] = []
    private let roundLabel = NSTextField(labelWithString: "1 von 4")

    // Center hero
    private let clockLabel = NSTextField(labelWithString: "25:00")
    private let trackView = NSView()
    private let trackFill = NSView()
    private var trackFillWidth: NSLayoutConstraint?
    private let detailLabel = NSTextField(labelWithString: "25 Min.")

    // Bottom glass dock (SessionStage sheet)
    private let dockCard = GlassCardView(cornerRadius: 38)
    private let assignmentRow = AssignmentRowButton()
    private let leftRoundButton = PillButton(icon: VectorIcons.icon(.stop, size: 18), style: .secondary)
    private let primaryButton = PillButton(title: "Start", icon: VectorIcons.icon(.play, size: 18), style: .primary)
    private let rightRoundButton = PillButton(title: "+5", style: .secondary)

    init(state: AppState) {
        self.state = state
        super.init(frame: .zero)
        setupUI()
        refresh()
    }

    required init?(coder: NSCoder) { fatalError() }

    private func setupUI() {
        // Header left: Mode capsule (`Fokus ⌄`)
        modeCapsule.translatesAutoresizingMaskIntoConstraints = false
        modeCapsuleButton.font = NSFont.systemFont(ofSize: 17, weight: .semibold)
        modeCapsuleButton.onClick = { [weak self] in self?.presentModeAndDurationMenu() }
        modeChevron.image = VectorIcons.icon(.chevronDown, size: 13)
        modeChevron.imageScaling = .scaleNone

        let modeInner = NSStackView(views: [modeCapsuleButton, modeChevron])
        modeInner.orientation = .horizontal
        modeInner.alignment = .centerY
        modeInner.spacing = 4
        modeInner.translatesAutoresizingMaskIntoConstraints = false
        modeCapsule.addSubview(modeInner)
        NSLayoutConstraint.activate([
            modeCapsule.heightAnchor.constraint(equalToConstant: 44),
            modeInner.leadingAnchor.constraint(equalTo: modeCapsule.leadingAnchor, constant: 6),
            modeInner.trailingAnchor.constraint(equalTo: modeCapsule.trailingAnchor, constant: -14),
            modeInner.centerYAnchor.constraint(equalTo: modeCapsule.centerYAnchor)
        ])

        // Header right: Cycle capsule (`● ● ○ ○  2 von 4`)
        roundCapsule.translatesAutoresizingMaskIntoConstraints = false
        dotsStack.orientation = .horizontal
        dotsStack.alignment = .centerY
        dotsStack.spacing = 4
        for _ in 0..<PomodoroConstants.focusCycleLength {
            let dot = NSView()
            dot.wantsLayer = true
            dot.layer?.cornerRadius = 3.5
            dot.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                dot.widthAnchor.constraint(equalToConstant: 7),
                dot.heightAnchor.constraint(equalToConstant: 7)
            ])
            roundDots.append(dot)
            dotsStack.addArrangedSubview(dot)
        }
        roundLabel.font = NSFont.systemFont(ofSize: 15, weight: .semibold)
        let roundInner = NSStackView(views: [dotsStack, roundLabel])
        roundInner.orientation = .horizontal
        roundInner.alignment = .centerY
        roundInner.spacing = 8
        roundInner.translatesAutoresizingMaskIntoConstraints = false
        roundCapsule.addSubview(roundInner)
        NSLayoutConstraint.activate([
            roundCapsule.heightAnchor.constraint(equalToConstant: 44),
            roundInner.leadingAnchor.constraint(equalTo: roundCapsule.leadingAnchor, constant: 16),
            roundInner.trailingAnchor.constraint(equalTo: roundCapsule.trailingAnchor, constant: -16),
            roundInner.centerYAnchor.constraint(equalTo: roundCapsule.centerYAnchor)
        ])

        let headerRow = NSStackView(views: [modeCapsule, NSView(), roundCapsule])
        headerRow.orientation = .horizontal
        headerRow.alignment = .centerY
        headerRow.translatesAutoresizingMaskIntoConstraints = false

        // Center hero: HUGE clock + horizontal track + detail
        clockLabel.alignment = .center
        clockLabel.font = PomodoroTypography.stageClockLarge

        trackView.wantsLayer = true
        trackView.layer?.cornerRadius = 3
        trackView.translatesAutoresizingMaskIntoConstraints = false
        trackFill.wantsLayer = true
        trackFill.layer?.cornerRadius = 3
        trackFill.translatesAutoresizingMaskIntoConstraints = false
        trackView.addSubview(trackFill)
        let fillW = trackFill.widthAnchor.constraint(equalTo: trackView.widthAnchor, multiplier: 0.001)
        trackFillWidth = fillW
        NSLayoutConstraint.activate([
            trackView.widthAnchor.constraint(equalToConstant: 250),
            trackView.heightAnchor.constraint(equalToConstant: 6),
            trackFill.leadingAnchor.constraint(equalTo: trackView.leadingAnchor),
            trackFill.topAnchor.constraint(equalTo: trackView.topAnchor),
            trackFill.bottomAnchor.constraint(equalTo: trackView.bottomAnchor),
            fillW
        ])

        detailLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 17, weight: .medium)
        detailLabel.alignment = .center

        let centerStack = NSStackView(views: [clockLabel, trackView, detailLabel])
        centerStack.orientation = .vertical
        centerStack.alignment = .centerX
        centerStack.spacing = 12
        centerStack.translatesAutoresizingMaskIntoConstraints = false

        // Bottom dock (`Glass(radius: 38)`, `padding: 10`, `gap: 8`)
        dockCard.translatesAutoresizingMaskIntoConstraints = false
        assignmentRow.onClick = { [weak self] anchor in
            self?.presentAssignmentMenu(from: anchor)
        }

        leftRoundButton.cornerRadius = 30
        leftRoundButton.onClick = { [weak self] in self?.handleLeftRoundTapped() }

        primaryButton.cornerRadius = 30
        primaryButton.font = NSFont.systemFont(ofSize: 19, weight: .bold)
        primaryButton.allowsHorizontalExpansion = true
        primaryButton.onClick = { [weak self] in self?.state.startOrToggleTimer() }

        rightRoundButton.cornerRadius = 30
        rightRoundButton.font = NSFont.systemFont(ofSize: 16, weight: .bold)
        rightRoundButton.onClick = { [weak self] in self?.state.extendTimer(minutes: 5) }

        let controlsRow = NSStackView(views: [leftRoundButton, primaryButton, rightRoundButton])
        controlsRow.orientation = .horizontal
        controlsRow.alignment = .centerY
        controlsRow.distribution = .fill
        controlsRow.spacing = 8

        NSLayoutConstraint.activate([
            leftRoundButton.widthAnchor.constraint(equalToConstant: 60),
            leftRoundButton.heightAnchor.constraint(equalToConstant: 60),
            primaryButton.heightAnchor.constraint(equalToConstant: 60),
            rightRoundButton.widthAnchor.constraint(equalToConstant: 60),
            rightRoundButton.heightAnchor.constraint(equalToConstant: 60)
        ])

        let dockInner = NSStackView(views: [assignmentRow, controlsRow])
        dockInner.orientation = .vertical
        dockInner.alignment = .leading
        dockInner.spacing = 8
        dockInner.translatesAutoresizingMaskIntoConstraints = false
        dockCard.addSubview(dockInner)

        NSLayoutConstraint.activate([
            dockInner.leadingAnchor.constraint(equalTo: dockCard.leadingAnchor, constant: 10),
            dockInner.trailingAnchor.constraint(equalTo: dockCard.trailingAnchor, constant: -10),
            dockInner.topAnchor.constraint(equalTo: dockCard.topAnchor, constant: 10),
            dockInner.bottomAnchor.constraint(equalTo: dockCard.bottomAnchor, constant: -10),
            assignmentRow.widthAnchor.constraint(equalTo: dockInner.widthAnchor),
            controlsRow.widthAnchor.constraint(equalTo: dockInner.widthAnchor)
        ])

        addSubview(headerRow)
        addSubview(centerStack)
        addSubview(dockCard)

        NSLayoutConstraint.activate([
            headerRow.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            headerRow.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            headerRow.topAnchor.constraint(equalTo: topAnchor, constant: 8),

            centerStack.centerXAnchor.constraint(equalTo: centerXAnchor),
            centerStack.centerYAnchor.constraint(equalTo: centerYAnchor, constant: -30),
            centerStack.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 16),
            centerStack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -16),

            dockCard.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            dockCard.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            dockCard.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -14)
        ])
    }

    func refresh() {
        let p = state.palette
        let glass = state.settings.glassEffectsEnabled
        let ts = state.timerState
        let now = Date()

        for c in [modeCapsule, roundCapsule, dockCard] {
            c.palette = p
            c.isGlassEnabled = glass
        }
        modeCapsuleButton.palette = p
        modeCapsuleButton.titleText = ts.activeMode.label
        modeChevron.contentTintColor = p.fg

        let round = TimerEngine.cycleRound(mode: ts.activeMode, completedFocusCountInCycle: ts.completedFocusCountInCycle)
        roundLabel.stringValue = "\(round) von \(PomodoroConstants.focusCycleLength)"
        roundLabel.textColor = p.fg
        for (idx, dot) in roundDots.enumerated() {
            dot.layer?.backgroundColor = (idx < round ? p.fg : p.track).cgColor
        }

        let remaining = TimerEngine.remainingSeconds(for: ts, now: now)
        let totalSecs = TimerEngine.sessionSeconds(for: ts)
        let totalMins = Int((Double(totalSecs) / 60.0).rounded())
        let progress = TimerEngine.progress(for: ts, now: now)
        let formatted = PomodoroDate.formatDurationClock(remaining)

        let font = formatted.count > 5 ? PomodoroTypography.stageClockCompact : PomodoroTypography.stageClockLarge
        clockLabel.attributedStringValue = NSAttributedString(string: formatted, attributes: [
            .font: font,
            .foregroundColor: p.fg,
            .kern: -font.pointSize * 0.045
        ])

        trackView.layer?.backgroundColor = p.track.cgColor
        trackFill.layer?.backgroundColor = p.fg.cgColor
        trackFillWidth?.isActive = false
        let nextFill = trackFill.widthAnchor.constraint(equalTo: trackView.widthAnchor, multiplier: CGFloat(max(0.001, progress)))
        nextFill.isActive = true
        trackFillWidth = nextFill

        if ts.status == .running {
            let endTime = PomodoroDate.formatTimeLabel(PomodoroDate.addSeconds(to: now, seconds: remaining))
            detailLabel.stringValue = "endet um \(endTime) · \(totalMins) Min."
        } else if ts.status == .paused {
            detailLabel.stringValue = "Pausiert · \(totalMins) Min."
        } else {
            detailLabel.stringValue = "\(totalMins) Min."
        }
        detailLabel.textColor = p.sub

        // AssignmentRow
        let task = state.task(by: ts.selectedTaskId)
        let tag = state.tag(by: task?.tagId ?? ts.selectedTagId)
        assignmentRow.update(
            title: task?.title ?? PomodoroConstants.freeSessionTitle,
            tagName: tag?.name,
            dotColor: tag.flatMap { NSColor.fromHex($0.color) } ?? p.muted,
            palette: p
        )

        // Controls
        let isIdle = (ts.status == .idle)
        let isBreak = (ts.activeMode != .focus)

        leftRoundButton.palette = p
        primaryButton.palette = p
        rightRoundButton.palette = p

        if isIdle && isBreak {
            leftRoundButton.isHidden = false
            leftRoundButton.icon = VectorIcons.icon(.skip, size: 18)
            leftRoundButton.toolTip = "Pause überspringen"
        } else if !isIdle {
            leftRoundButton.isHidden = false
            leftRoundButton.icon = VectorIcons.icon(isBreak ? .skip : .stop, size: 18)
            leftRoundButton.toolTip = isBreak ? "Pause überspringen" : "Session beenden"
        } else {
            leftRoundButton.isHidden = true
        }

        rightRoundButton.isHidden = isIdle

        switch ts.status {
        case .idle:
            primaryButton.titleText = "Start"
            primaryButton.icon = VectorIcons.icon(.play, size: 18)
        case .running:
            primaryButton.titleText = "Pause"
            primaryButton.icon = VectorIcons.icon(.pause, size: 18)
        case .paused:
            primaryButton.titleText = "Weiter"
            primaryButton.icon = VectorIcons.icon(.play, size: 18)
        }
    }

    // MARK: - Actions

    private func handleLeftRoundTapped() {
        let ts = state.timerState
        if ts.status == .idle && ts.activeMode != .focus {
            state.setTimerMode(.focus)
            return
        }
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
        alert.messageText = "Session vorzeitig beenden?"
        let mins = max(1, Int((Double(elapsed) / 60.0).rounded()))
        alert.informativeText = "Bisher \(PomodoroDate.formatMinutesLong(mins)) Fokus."
        alert.addButton(withTitle: "Speichern und beenden")
        alert.addButton(withTitle: "Verwerfen")
        alert.addButton(withTitle: "Weitermachen")
        if let win = window {
            alert.beginSheetModal(for: win) { [weak self] resp in
                if resp == .alertFirstButtonReturn {
                    self?.state.finishTimerNow(saveFocus: true)
                } else if resp == .alertSecondButtonReturn {
                    self?.state.resetTimer()
                    self?.state.postToast("Session verworfen")
                }
            }
        } else {
            state.finishTimerNow(saveFocus: true)
        }
    }

    private func presentModeAndDurationMenu() {
        let ts = state.timerState
        let modesGroup = TimerMode.allCases.map { mode -> NSMenuItem in
            let mins = mode == .focus ? ts.focusMinutes : (mode == .shortBreak ? ts.shortBreakMinutes : ts.longBreakMinutes)
            let item = CommandItem("\(mode.label) (\(mins) Min.)", when: { [weak self] in self?.state.timerState.status == .idle }) { [weak self] in
                self?.state.setTimerMode(mode)
            }
            item.setChecked(ts.activeMode == mode)
            return item
        }

        let currentMins = ts.activeMode == .focus ? ts.focusMinutes : (ts.activeMode == .shortBreak ? ts.shortBreakMinutes : ts.longBreakMinutes)
        let shorter = TimerEngine.stepDurationMinutes(current: currentMins, direction: -1)
        let longer = TimerEngine.stepDurationMinutes(current: currentMins, direction: 1)
        let durationGroup: [NSMenuItem] = [
            .note("Dauer für \(ts.activeMode.label): \(currentMins) Min."),
            CommandItem("Kürzer (\(shorter) Min.)") { [weak self] in self?.applyDuration(shorter) },
            CommandItem("Länger (\(longer) Min.)") { [weak self] in self?.applyDuration(longer) }
        ]
        var resetGroup: [NSMenuItem] = []
        if ts.status != .idle {
            resetGroup.append(CommandItem("Timer zurücksetzen") { [weak self] in self?.state.resetTimer() })
        }

        let menu = NSMenu(title: "Modus & Dauer", groups: [modesGroup, durationGroup, resetGroup])
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: modeCapsule.bounds.height + 4), in: modeCapsule)
    }

    private func applyDuration(_ mins: Int) {
        switch state.timerState.activeMode {
        case .focus: state.setTimerDurations(focus: mins)
        case .shortBreak: state.setTimerDurations(shortBreak: mins)
        case .longBreak: state.setTimerDurations(longBreak: mins)
        }
    }

    private func presentAssignmentMenu(from anchor: NSView) {
        let ts = state.timerState
        let tagItems = state.activeTags.map { tag -> NSMenuItem in
            let item = CommandItem("Freie Session · \(tag.name)") { [weak self] in
                self?.state.selectTimerTag(tag.id)
            }
            item.setChecked(ts.selectedTaskId == nil && ts.selectedTagId == tag.id)
            return item
        }
        let openTasks = state.tasks.filter { !$0.isDeleted && !$0.isCompleted }
        let taskItems = openTasks.prefix(15).map { task -> NSMenuItem in
            let tName = state.tag(by: task.tagId)?.name ?? "Allgemein"
            let item = CommandItem("\(task.title) · \(tName)") { [weak self] in
                self?.state.selectTimerTask(task.id)
            }
            item.setChecked(ts.selectedTaskId == task.id)
            return item
        }
        let menu = NSMenu(title: "Zuordnung", groups: [
            [.note("Freie Session mit Tag")] + tagItems,
            openTasks.isEmpty ? [] : ([.note("Offene Aufgaben")] + taskItems)
        ])
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: anchor.bounds.height + 4), in: anchor)
    }
}

final class FlippedClipContentView: NSView {
    override var isFlipped: Bool { true }
}
