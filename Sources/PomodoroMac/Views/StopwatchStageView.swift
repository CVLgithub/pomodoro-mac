import AppKit
import PomodoroCore

/// Exact 1:1 port of the Web App's Stopwatch screen (`app/(tabs)/today.tsx` + `SessionStage.tsx`):
/// - Header: `Stoppuhr` 28pt bold on left, `TodayCapsule` with progress outline on right
/// - Center: Eyebrow status dot + label (`Bereit`/`Aktiv`/`Pause`), HUGE bold tabular clock, secondary elapsed line
/// - Bottom glass dock (`radius: 38`): `AssignmentRow` + `ControlRow` (`■` + `Start`/`Pause`/`Weiter`)
final class StopwatchStageView: NSView {
    private let state: AppState

    private let titleLabel = NSTextField(labelWithString: "Stoppuhr")
    private let todayCapsule = TodayCapsuleView()

    private let statusDot = ColorDotView(diameter: 8)
    private let statusLabel = NSTextField(labelWithString: "Bereit")
    private let clockLabel = NSTextField(labelWithString: "00:00")
    private let secondaryLabel = NSTextField(labelWithString: "")

    private let dockCard = GlassCardView(cornerRadius: 38)
    private let assignmentRow = AssignmentRowButton()
    private let stopButton = PillButton(icon: VectorIcons.icon(.stop, size: 18), style: .secondary)
    private let primaryButton = PillButton(title: "Start", icon: VectorIcons.icon(.play, size: 18), style: .primary)

    init(state: AppState) {
        self.state = state
        super.init(frame: .zero)
        setupUI()
        refresh()
    }

    required init?(coder: NSCoder) { fatalError() }

    private func setupUI() {
        titleLabel.font = PomodoroTypography.pageTitle
        let headerRow = NSStackView(views: [titleLabel, NSView(), todayCapsule])
        headerRow.orientation = .horizontal
        headerRow.alignment = .centerY
        headerRow.translatesAutoresizingMaskIntoConstraints = false

        statusLabel.font = NSFont.systemFont(ofSize: 15, weight: .semibold)
        let eyebrow = NSStackView(views: [statusDot, statusLabel])
        eyebrow.orientation = .horizontal
        eyebrow.alignment = .centerY
        eyebrow.spacing = 8

        clockLabel.alignment = .center
        secondaryLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 17, weight: .medium)
        secondaryLabel.alignment = .center

        let centerStack = NSStackView(views: [eyebrow, clockLabel, secondaryLabel])
        centerStack.orientation = .vertical
        centerStack.alignment = .centerX
        centerStack.spacing = 12
        centerStack.translatesAutoresizingMaskIntoConstraints = false

        dockCard.translatesAutoresizingMaskIntoConstraints = false
        assignmentRow.onClick = { [weak self] anchor in
            self?.presentAssignmentMenu(from: anchor)
        }

        stopButton.cornerRadius = 30
        stopButton.toolTip = "Session beenden"
        stopButton.onClick = { [weak self] in self?.state.stopStopwatch() }

        primaryButton.cornerRadius = 30
        primaryButton.font = NSFont.systemFont(ofSize: 19, weight: .bold)
        primaryButton.allowsHorizontalExpansion = true
        primaryButton.onClick = { [weak self] in
            guard let self = self else { return }
            if self.state.stopwatchState.status == .idle {
                self.state.startStopwatch()
            } else {
                self.state.switchStopwatchPhase()
            }
        }

        let controls = NSStackView(views: [stopButton, primaryButton])
        controls.orientation = .horizontal
        controls.alignment = .centerY
        controls.distribution = .fill
        controls.spacing = 8

        NSLayoutConstraint.activate([
            stopButton.widthAnchor.constraint(equalToConstant: 60),
            stopButton.heightAnchor.constraint(equalToConstant: 60),
            primaryButton.heightAnchor.constraint(equalToConstant: 60)
        ])

        let dockInner = NSStackView(views: [assignmentRow, controls])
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
            controls.widthAnchor.constraint(equalTo: dockInner.widthAnchor)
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
        let sw = state.stopwatchState

        titleLabel.textColor = p.fg
        todayCapsule.palette = p
        todayCapsule.isGlassEnabled = glass
        todayCapsule.todayMinutes = state.todayFocusMinutes()
        todayCapsule.goalHours = state.settings.notifications.dailyFocusGoalHours

        dockCard.palette = p
        dockCard.isGlassEnabled = glass
        stopButton.palette = p
        primaryButton.palette = p

        let isRunning = (sw.status == .running)
        let isActive = (sw.phase == .active)
        let activeSecs = StopwatchEngine.totalActiveSeconds(sw)
        let breakSecs = StopwatchEngine.totalBreakSeconds(sw)
        let shownSecs = (isRunning && !isActive) ? breakSecs : activeSecs
        let formatted = PomodoroDate.formatElapsedClock(shownSecs)

        statusDot.dotColor = !isRunning ? p.muted : (isActive ? p.success : p.warning)
        statusLabel.stringValue = !isRunning ? "Bereit" : (isActive ? "Aktiv" : "Pause")
        statusLabel.textColor = p.fg

        let font = formatted.count > 5 ? PomodoroTypography.stageClockCompact : PomodoroTypography.stageClockLarge
        clockLabel.attributedStringValue = NSAttributedString(string: formatted, attributes: [
            .font: font,
            .foregroundColor: p.fg,
            .kern: -font.pointSize * 0.045
        ])

        if isRunning {
            secondaryLabel.isHidden = false
            secondaryLabel.stringValue = isActive
                ? "Pause bisher \(PomodoroDate.formatElapsedClock(breakSecs))"
                : "Aktive Zeit \(PomodoroDate.formatElapsedClock(activeSecs))"
            secondaryLabel.textColor = p.sub
        } else {
            secondaryLabel.isHidden = true
        }

        let task = state.task(by: sw.selectedTaskId)
        let tag = state.tag(by: task?.tagId ?? sw.selectedTagId)
        assignmentRow.update(
            title: task?.title ?? PomodoroConstants.freeSessionTitle,
            tagName: tag?.name,
            dotColor: tag.flatMap { NSColor.fromHex($0.color) } ?? p.muted,
            palette: p
        )

        stopButton.isHidden = !isRunning
        if !isRunning {
            primaryButton.titleText = "Start"
            primaryButton.icon = VectorIcons.icon(.play, size: 18)
        } else if isActive {
            primaryButton.titleText = "Pause"
            primaryButton.icon = VectorIcons.icon(.pause, size: 18)
        } else {
            primaryButton.titleText = "Weiter"
            primaryButton.icon = VectorIcons.icon(.play, size: 18)
        }
    }

    private func presentAssignmentMenu(from anchor: NSView) {
        let sw = state.stopwatchState
        let tagItems = state.activeTags.map { tag -> NSMenuItem in
            let item = CommandItem("Freie Session · \(tag.name)") { [weak self] in
                self?.state.selectStopwatchTag(tag.id)
            }
            item.setChecked(sw.selectedTaskId == nil && sw.selectedTagId == tag.id)
            return item
        }
        let openTasks = state.tasks.filter { !$0.isDeleted && !$0.isCompleted }
        let taskItems = openTasks.prefix(15).map { task -> NSMenuItem in
            let tName = state.tag(by: task.tagId)?.name ?? "Allgemein"
            let item = CommandItem("\(task.title) · \(tName)") { [weak self] in
                self?.state.selectStopwatchTask(task.id)
            }
            item.setChecked(sw.selectedTaskId == task.id)
            return item
        }
        let menu = NSMenu(title: "Zuordnung", groups: [
            [.note("Freie Session mit Tag")] + tagItems,
            openTasks.isEmpty ? [] : ([.note("Offene Aufgaben")] + taskItems)
        ])
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: anchor.bounds.height + 4), in: anchor)
    }
}
