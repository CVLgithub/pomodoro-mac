import AppKit
import PomodoroCore

/// Stopwatch screen tracking active focus & break phases separately with 30s minimum session threshold.
final class StopwatchStageView: NSView {
    private let state: AppState
    private let scrollView = NSScrollView()
    private let contentStack = NSStackView()

    private let stageCard = GlassCardView(cornerRadius: 22)
    private let phaseBadge = NSTextField(labelWithString: "Bereit")
    private let clockLabel = NSTextField(labelWithString: "00:00")
    private let breakSubLabel = NSTextField(labelWithString: "Pause: 00:00")

    private let startButton = PillButton(title: "Start", icon: VectorIcons.icon(.play, size: 15), style: .primary)
    private let phaseButton = PillButton(title: "Pause", icon: VectorIcons.icon(.pause, size: 15), style: .secondary)
    private let stopButton = PillButton(title: "Beenden & Speichern", icon: VectorIcons.icon(.stop, size: 13), style: .accent)

    private let assignCard = GlassCardView(cornerRadius: 16)
    private let assignDot = ColorDotView(diameter: 10)
    private let assignTitle = NSTextField(labelWithString: "Zuordnung")
    private let taskPopup = NSPopUpButton(frame: .zero, pullsDown: false)
    private let tagPopup = NSPopUpButton(frame: .zero, pullsDown: false)
    private var taskIds: [String?] = []
    private var tagIds: [String] = []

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
            contentStack.topAnchor.constraint(equalTo: docView.topAnchor, constant: 32),
            contentStack.bottomAnchor.constraint(equalTo: docView.bottomAnchor, constant: -28),
            contentStack.centerXAnchor.constraint(equalTo: docView.centerXAnchor)
        ])

        stageCard.translatesAutoresizingMaskIntoConstraints = false
        contentStack.addArrangedSubview(stageCard)

        phaseBadge.font = PomodoroTypography.micro
        phaseBadge.alignment = .center
        clockLabel.font = PomodoroTypography.heroClock
        clockLabel.alignment = .center
        breakSubLabel.font = PomodoroTypography.body

        startButton.cornerRadius = 14
        startButton.onClick = { [weak self] in self?.state.startStopwatch() }
        phaseButton.cornerRadius = 12
        phaseButton.onClick = { [weak self] in self?.state.switchStopwatchPhase() }
        stopButton.cornerRadius = 12
        stopButton.onClick = { [weak self] in self?.state.stopStopwatch() }

        let controls = NSStackView(views: [startButton, phaseButton, stopButton])
        controls.orientation = .horizontal
        controls.alignment = .centerY
        controls.spacing = 10

        let hint = NSTextField(labelWithString: "Messungen unter 30 Sekunden Fokuszeit werden nicht gespeichert.")
        hint.font = PomodoroTypography.meta
        hint.alignment = .center

        let stack = NSStackView(views: [phaseBadge, clockLabel, breakSubLabel, controls, hint])
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 16
        stack.translatesAutoresizingMaskIntoConstraints = false
        stageCard.addSubview(stack)

        NSLayoutConstraint.activate([
            stageCard.widthAnchor.constraint(equalToConstant: 520),
            startButton.heightAnchor.constraint(equalToConstant: 42),
            startButton.widthAnchor.constraint(greaterThanOrEqualToConstant: 140),
            phaseButton.heightAnchor.constraint(equalToConstant: 42),
            stopButton.heightAnchor.constraint(equalToConstant: 42),
            stack.leadingAnchor.constraint(equalTo: stageCard.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(equalTo: stageCard.trailingAnchor, constant: -24),
            stack.topAnchor.constraint(equalTo: stageCard.topAnchor, constant: 28),
            stack.bottomAnchor.constraint(equalTo: stageCard.bottomAnchor, constant: -24)
        ])

        // Assignment card
        assignCard.translatesAutoresizingMaskIntoConstraints = false
        contentStack.addArrangedSubview(assignCard)

        assignTitle.font = PomodoroTypography.cardTitle
        let header = NSStackView(views: [assignDot, assignTitle, NSView()])
        header.orientation = .horizontal
        header.alignment = .centerY
        header.spacing = 8

        let taskLbl = NSTextField(labelWithString: "Aufgabe")
        taskLbl.font = PomodoroTypography.meta
        taskPopup.target = self
        taskPopup.action = #selector(taskChanged)

        let tagLbl = NSTextField(labelWithString: "Tag")
        tagLbl.font = PomodoroTypography.meta
        tagPopup.target = self
        tagPopup.action = #selector(tagChanged)

        let r1 = NSStackView(views: [taskLbl, taskPopup])
        r1.orientation = .horizontal
        r1.alignment = .centerY
        r1.spacing = 12
        let r2 = NSStackView(views: [tagLbl, tagPopup])
        r2.orientation = .horizontal
        r2.alignment = .centerY
        r2.spacing = 12

        let aStack = NSStackView(views: [header, r1, r2])
        aStack.orientation = .vertical
        aStack.alignment = .leading
        aStack.spacing = 10
        aStack.translatesAutoresizingMaskIntoConstraints = false
        assignCard.addSubview(aStack)

        NSLayoutConstraint.activate([
            assignCard.widthAnchor.constraint(equalToConstant: 520),
            aStack.leadingAnchor.constraint(equalTo: assignCard.leadingAnchor, constant: 18),
            aStack.trailingAnchor.constraint(equalTo: assignCard.trailingAnchor, constant: -18),
            aStack.topAnchor.constraint(equalTo: assignCard.topAnchor, constant: 16),
            aStack.bottomAnchor.constraint(equalTo: assignCard.bottomAnchor, constant: -16),
            r1.widthAnchor.constraint(equalTo: aStack.widthAnchor),
            r2.widthAnchor.constraint(equalTo: aStack.widthAnchor),
            taskLbl.widthAnchor.constraint(equalToConstant: 68),
            tagLbl.widthAnchor.constraint(equalToConstant: 68)
        ])
    }

    func refresh() {
        let p = state.palette
        let sw = state.stopwatchState

        stageCard.palette = p
        stageCard.isGlassEnabled = state.settings.glassEffectsEnabled
        assignCard.palette = p
        assignCard.isGlassEnabled = state.settings.glassEffectsEnabled
        for btn in [startButton, phaseButton, stopButton] { btn.palette = p }

        let activeSec = StopwatchEngine.totalActiveSeconds(sw)
        let breakSec = StopwatchEngine.totalBreakSeconds(sw)

        clockLabel.textColor = p.fg
        breakSubLabel.textColor = p.muted
        assignTitle.textColor = p.fg

        if sw.status == .idle {
            phaseBadge.stringValue = "STOPPUHR · BEREIT"
            phaseBadge.textColor = p.muted
            clockLabel.stringValue = "00:00"
            breakSubLabel.stringValue = "Aktiv- und Pausenzeit werden getrennt erfasst"
            startButton.isHidden = false
            phaseButton.isHidden = true
            stopButton.isHidden = true
        } else {
            let isBreak = sw.phase == .break
            phaseBadge.stringValue = isBreak ? "PAUSE LÄUFT" : "FOKUS LÄUFT"
            phaseBadge.textColor = isBreak ? p.warning : p.success
            clockLabel.stringValue = PomodoroDate.formatElapsedClock(activeSec)
            breakSubLabel.stringValue = "Pausenzeit: \(PomodoroDate.formatElapsedClock(breakSec))"
            startButton.isHidden = true
            phaseButton.isHidden = false
            phaseButton.titleText = isBreak ? "Weiter" : "Pause"
            phaseButton.icon = VectorIcons.icon(isBreak ? .play : .pause, size: 15)
            stopButton.isHidden = false
        }

        assignDot.dotColor = state.tag(by: sw.selectedTagId).flatMap { NSColor.fromHex($0.color) } ?? p.accent

        taskPopup.removeAllItems()
        taskIds = [nil]
        taskPopup.addItem(withTitle: "Freie Session (ohne Aufgabe)")
        for t in state.tasks where !t.isDeleted && !t.isCompleted {
            taskIds.append(t.id)
            taskPopup.addItem(withTitle: "\(t.title) · \(state.tag(by: t.tagId)?.name ?? "Allgemein")")
        }
        if let sid = sw.selectedTaskId, let idx = taskIds.firstIndex(of: sid) {
            taskPopup.selectItem(at: idx)
        } else {
            taskPopup.selectItem(at: 0)
        }

        tagPopup.removeAllItems()
        tagIds = []
        for tag in state.activeTags {
            tagIds.append(tag.id)
            tagPopup.addItem(withTitle: tag.name)
        }
        if let idx = tagIds.firstIndex(of: sw.selectedTagId) {
            tagPopup.selectItem(at: idx)
        }
        tagPopup.isEnabled = (sw.selectedTaskId == nil)
    }

    @objc private func taskChanged() {
        let idx = taskPopup.indexOfSelectedItem
        guard idx >= 0 && idx < taskIds.count else { return }
        state.selectStopwatchTask(taskIds[idx])
    }

    @objc private func tagChanged() {
        let idx = tagPopup.indexOfSelectedItem
        guard idx >= 0 && idx < tagIds.count else { return }
        state.selectStopwatchTag(tagIds[idx])
    }
}
