import AppKit
import PomodoroCore

enum SidebarDestination: String, CaseIterable {
    case timer
    case stopwatch
    case tasks
    case stats
    case settings

    var title: String {
        switch self {
        case .timer: return "Timer"
        case .stopwatch: return "Stoppuhr"
        case .tasks: return "Aufgaben"
        case .stats: return "Statistik"
        case .settings: return "Einstellungen"
        }
    }

    var icon: VectorIcons.Name {
        switch self {
        case .timer: return .timer
        case .stopwatch: return .stopwatch
        case .tasks: return .tasks
        case .stats: return .stats
        case .settings: return .settings
        }
    }
}

/// Primary macOS application window with sidebar navigation, live mini status pill, toast overlay,
/// and automated Demo UI screenshot exporter (`--render-demo-screenshots`).
final class MainWindowController: NSWindowController, NSWindowDelegate {
    private let state: AppState
    private var destination: SidebarDestination = .timer

    private let backdropView = AmbientBackdropView()
    private let sidebarCard = GlassCardView(cornerRadius: 16)
    private let brandLabel = NSTextField(labelWithString: "Pomodoro")
    private let demoPill = NSTextField(labelWithString: "DEMO")
    private let navStack = NSStackView()
    private var navButtons: [SidebarDestination: PillButton] = [:]
    private let miniStatusCard = GlassCardView(cornerRadius: 12)
    private let miniStatusTitle = NSTextField(labelWithString: "Bereit")
    private let miniStatusSub = NSTextField(labelWithString: "Heute 0 Min.")
    private let contentHost = NSView()

    // Toast overlay
    private let toastCard = GlassCardView(cornerRadius: 12)
    private let toastLabel = NSTextField(labelWithString: "")
    private var toastHideWorkItem: DispatchWorkItem?

    // Views
    private lazy var timerView = TimerStageView(state: state)
    private lazy var stopwatchView = StopwatchStageView(state: state)
    private lazy var tasksView = TasksAndCalendarView(state: state)
    private lazy var statsView = StatsView(state: state)
    private lazy var settingsView = SettingsView(state: state)

    var onWindowVisibilityDidChange: ((Bool) -> Void)?

    var isShown: Bool {
        window?.isVisible == true
    }

    init(state: AppState) {
        self.state = state
        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 980, height: 680),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        win.title = "Pomodoro"
        win.titlebarAppearsTransparent = true
        win.titleVisibility = .hidden
        win.minSize = NSSize(width: 780, height: 540)
        win.isReleasedWhenClosed = false
        win.setFrameAutosaveName("de.cvl.pomodoro-mac.mainWindow")
        win.center()

        super.init(window: win)
        win.delegate = self

        setupLayout(in: win)
        bindNotifications()
        go(to: .timer)
        applyThemeAndRefresh()
    }

    required init?(coder: NSCoder) { fatalError() }

    private func setupLayout(in window: NSWindow) {
        backdropView.translatesAutoresizingMaskIntoConstraints = false
        window.contentView = backdropView

        sidebarCard.translatesAutoresizingMaskIntoConstraints = false
        contentHost.translatesAutoresizingMaskIntoConstraints = false
        backdropView.addSubview(sidebarCard)
        backdropView.addSubview(contentHost)

        // Sidebar contents
        brandLabel.font = NSFont.systemFont(ofSize: 17, weight: .bold)
        demoPill.font = PomodoroTypography.micro
        demoPill.alignment = .center
        demoPill.wantsLayer = true
        demoPill.layer?.cornerRadius = 6

        let brandRow = NSStackView(views: [brandLabel, demoPill, NSView()])
        brandRow.orientation = .horizontal
        brandRow.alignment = .centerY
        brandRow.spacing = 8

        navStack.orientation = .vertical
        navStack.alignment = .leading
        navStack.spacing = 6
        for dest in SidebarDestination.allCases {
            let btn = PillButton(title: dest.title, icon: VectorIcons.icon(dest.icon, size: 15), style: .subtle) { [weak self] in
                self?.go(to: dest)
            }
            btn.cornerRadius = 10
            btn.translatesAutoresizingMaskIntoConstraints = false
            navButtons[dest] = btn
            navStack.addArrangedSubview(btn)
            btn.widthAnchor.constraint(equalTo: navStack.widthAnchor).isActive = true
            btn.heightAnchor.constraint(equalToConstant: 36).isActive = true
        }

        // Live mini-status card at sidebar bottom
        miniStatusTitle.font = PomodoroTypography.cardTitle
        miniStatusSub.font = PomodoroTypography.meta
        let miniStack = NSStackView(views: [miniStatusTitle, miniStatusSub])
        miniStack.orientation = .vertical
        miniStack.alignment = .leading
        miniStack.spacing = 2
        miniStack.translatesAutoresizingMaskIntoConstraints = false
        miniStatusCard.addSubview(miniStack)
        NSLayoutConstraint.activate([
            miniStack.leadingAnchor.constraint(equalTo: miniStatusCard.leadingAnchor, constant: 12),
            miniStack.trailingAnchor.constraint(equalTo: miniStatusCard.trailingAnchor, constant: -12),
            miniStack.topAnchor.constraint(equalTo: miniStatusCard.topAnchor, constant: 10),
            miniStack.bottomAnchor.constraint(equalTo: miniStatusCard.bottomAnchor, constant: -10)
        ])

        let sidebarInner = NSStackView(views: [brandRow, navStack, NSView(), miniStatusCard])
        sidebarInner.orientation = .vertical
        sidebarInner.alignment = .leading
        sidebarInner.spacing = 16
        sidebarInner.translatesAutoresizingMaskIntoConstraints = false
        sidebarCard.addSubview(sidebarInner)

        // Toast overlay
        toastCard.translatesAutoresizingMaskIntoConstraints = false
        toastCard.isHidden = true
        toastLabel.font = PomodoroTypography.bodyMedium
        toastLabel.translatesAutoresizingMaskIntoConstraints = false
        toastCard.addSubview(toastLabel)
        backdropView.addSubview(toastCard)

        NSLayoutConstraint.activate([
            sidebarCard.leadingAnchor.constraint(equalTo: backdropView.leadingAnchor, constant: 12),
            sidebarCard.topAnchor.constraint(equalTo: backdropView.topAnchor, constant: 12),
            sidebarCard.bottomAnchor.constraint(equalTo: backdropView.bottomAnchor, constant: -12),
            sidebarCard.widthAnchor.constraint(equalToConstant: 214),

            sidebarInner.leadingAnchor.constraint(equalTo: sidebarCard.leadingAnchor, constant: 12),
            sidebarInner.trailingAnchor.constraint(equalTo: sidebarCard.trailingAnchor, constant: -12),
            sidebarInner.topAnchor.constraint(equalTo: sidebarCard.topAnchor, constant: 38),
            sidebarInner.bottomAnchor.constraint(equalTo: sidebarCard.bottomAnchor, constant: -12),
            navStack.widthAnchor.constraint(equalTo: sidebarInner.widthAnchor),
            miniStatusCard.widthAnchor.constraint(equalTo: sidebarInner.widthAnchor),

            contentHost.leadingAnchor.constraint(equalTo: sidebarCard.trailingAnchor, constant: 8),
            contentHost.trailingAnchor.constraint(equalTo: backdropView.trailingAnchor),
            contentHost.topAnchor.constraint(equalTo: backdropView.topAnchor, constant: 12),
            contentHost.bottomAnchor.constraint(equalTo: backdropView.bottomAnchor),

            toastCard.centerXAnchor.constraint(equalTo: contentHost.centerXAnchor),
            toastCard.bottomAnchor.constraint(equalTo: backdropView.bottomAnchor, constant: -22),
            toastLabel.leadingAnchor.constraint(equalTo: toastCard.leadingAnchor, constant: 16),
            toastLabel.trailingAnchor.constraint(equalTo: toastCard.trailingAnchor, constant: -16),
            toastLabel.topAnchor.constraint(equalTo: toastCard.topAnchor, constant: 10),
            toastLabel.bottomAnchor.constraint(equalTo: toastCard.bottomAnchor, constant: -10)
        ])

        tasksView.onStartFocusTask = { [weak self] _ in
            self?.go(to: .timer)
        }
    }

    private func bindNotifications() {
        let nc = NotificationCenter.default
        nc.addObserver(self, selector: #selector(handleDataChange), name: .pomodoroDataDidChange, object: state)
        nc.addObserver(self, selector: #selector(handleTick), name: .pomodoroTickDidFire, object: state)
        nc.addObserver(self, selector: #selector(handleThemeChange), name: .pomodoroThemeDidChange, object: state)
        nc.addObserver(self, selector: #selector(handleToast(_:)), name: .pomodoroToastDidPost, object: state)
    }

    // MARK: - Navigation & Presentation

    func bringToFront() {
        if NSApp.activationPolicy() != .regular {
            NSApp.setActivationPolicy(.regular)
        }
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        onWindowVisibilityDidChange?(true)
    }

    func go(to next: SidebarDestination) {
        destination = next
        contentHost.subviews.forEach { $0.removeFromSuperview() }

        let targetView: NSView
        switch next {
        case .timer: targetView = timerView
        case .stopwatch: targetView = stopwatchView
        case .tasks: targetView = tasksView
        case .stats: targetView = statsView
        case .settings: targetView = settingsView
        }
        targetView.translatesAutoresizingMaskIntoConstraints = false
        contentHost.addSubview(targetView)
        NSLayoutConstraint.activate([
            targetView.leadingAnchor.constraint(equalTo: contentHost.leadingAnchor),
            targetView.trailingAnchor.constraint(equalTo: contentHost.trailingAnchor),
            targetView.topAnchor.constraint(equalTo: contentHost.topAnchor),
            targetView.bottomAnchor.constraint(equalTo: contentHost.bottomAnchor)
        ])
        refreshCurrentView()
        updateNavStyles()
    }

    func focusQuickAddTask() {
        bringToFront()
        go(to: .tasks)
        tasksView.focusQuickAdd()
    }

    func windowWillClose(_ notification: Notification) {
        onWindowVisibilityDidChange?(false)
    }

    // MARK: - Refresh

    @objc private func handleDataChange() {
        updateMiniStatus()
        refreshCurrentView()
    }

    @objc private func handleTick() {
        updateMiniStatus()
        if destination == .timer { timerView.refresh() }
        if destination == .stopwatch { stopwatchView.refresh() }
    }

    @objc private func handleThemeChange() {
        applyThemeAndRefresh()
    }

    @objc private func handleToast(_ note: Notification) {
        guard let msg = note.userInfo?["toast"] as? ToastMessage else { return }
        let p = state.palette
        toastCard.palette = p
        toastCard.isGlassEnabled = state.settings.glassEffectsEnabled
        toastLabel.stringValue = msg.text
        toastLabel.textColor = msg.isError ? p.danger : p.fg
        toastCard.isHidden = false

        toastHideWorkItem?.cancel()
        let hide = DispatchWorkItem { [weak self] in
            self?.toastCard.isHidden = true
        }
        toastHideWorkItem = hide
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.2, execute: hide)
    }

    private func applyThemeAndRefresh() {
        let p = state.palette
        window?.appearance = NSAppearance(named: p.isDark ? .darkAqua : .aqua)
        backdropView.palette = p
        sidebarCard.palette = p
        sidebarCard.isGlassEnabled = state.settings.glassEffectsEnabled
        miniStatusCard.palette = p
        miniStatusCard.isGlassEnabled = state.settings.glassEffectsEnabled
        brandLabel.textColor = p.fg
        demoPill.isHidden = !state.isDemoMode
        demoPill.textColor = p.accent
        demoPill.layer?.backgroundColor = p.accent.withAlphaComponent(0.16).cgColor

        updateNavStyles()
        updateMiniStatus()
        refreshCurrentView()
    }

    private func updateNavStyles() {
        let p = state.palette
        for (dest, btn) in navButtons {
            btn.palette = p
            btn.style = (dest == destination) ? .primary : .subtle
        }
    }

    private func updateMiniStatus() {
        let p = state.palette
        let pres = state.menuBarPresentation()
        miniStatusTitle.textColor = pres.isActive ? p.accent : p.fg
        miniStatusSub.textColor = p.muted

        if state.timerState.status != .idle {
            let rem = TimerEngine.remainingSeconds(for: state.timerState)
            miniStatusTitle.stringValue = "\(state.timerState.activeMode.shortLabel) · \(PomodoroDate.formatDurationClock(rem))"
        } else if state.stopwatchState.status == .running {
            let el = StopwatchEngine.totalActiveSeconds(state.stopwatchState)
            miniStatusTitle.stringValue = "Stoppuhr · \(PomodoroDate.formatElapsedClock(el))"
        } else {
            miniStatusTitle.stringValue = "Bereit"
        }
        miniStatusSub.stringValue = "Heute: \(PomodoroDate.formatMinutesLong(state.todayFocusMinutes()))"
    }

    private func refreshCurrentView() {
        switch destination {
        case .timer: timerView.refresh()
        case .stopwatch: stopwatchView.refresh()
        case .tasks: tasksView.refresh()
        case .stats: statsView.refresh()
        case .settings: settingsView.refresh()
        }
    }

    // MARK: - Automated CI Demo Screenshot Exporter

    func captureDemoScreenshots(to outputDir: URL, popoverView: NSView?, completion: @escaping (Bool) -> Void) {
        try? FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)
        window?.setFrame(NSRect(x: 100, y: 100, width: 1040, height: 700), display: true)
        window?.orderFrontRegardless()

        // Start a live running focus timer so screenshots show active progress ring & live menu bar state!
        state.startOrToggleTimer()

        let captures: [(String, PomodoroThemeName, SidebarDestination)] = [
            ("01-timer-nebel.png", .nebel, .timer),
            ("02-timer-glut.png", .glut, .timer),
            ("03-stopwatch-graphit.png", .graphit, .stopwatch),
            ("04-tasks-nebel.png", .nebel, .tasks),
            ("05-stats-wald.png", .wald, .stats),
            ("06-settings-taskbar-nebel.png", .nebel, .settings)
        ]

        var allOk = true
        for (filename, theme, dest) in captures {
            state.updateSettings { $0.theme = theme }
            go(to: dest)
            window?.contentView?.layoutSubtreeIfNeeded()
            RunLoop.current.run(until: Date().addingTimeInterval(0.08))
            if let view = window?.contentView, !saveSnapshot(of: view, to: outputDir.appendingPathComponent(filename)) {
                allOk = false
            }
        }

        // Also snapshot the Menu Bar Popover directly in a crisp host window!
        if let pop = popoverView {
            state.updateSettings { $0.theme = .nebel }
            let host = NSWindow(
                contentRect: NSRect(x: 120, y: 120, width: 344, height: 508),
                styleMask: [.borderless],
                backing: .buffered,
                defer: false
            )
            host.appearance = NSAppearance(named: .aqua)
            host.contentView = pop
            pop.frame = NSRect(x: 0, y: 0, width: 344, height: 508)
            pop.layoutSubtreeIfNeeded()
            host.orderFrontRegardless()
            RunLoop.current.run(until: Date().addingTimeInterval(0.08))
            if !saveSnapshot(of: pop, to: outputDir.appendingPathComponent("07-menubar-popover.png")) {
                allOk = false
            }
            host.orderOut(nil)
        }

        completion(allOk)
    }

    private func saveSnapshot(of view: NSView, to url: URL) -> Bool {
        let bounds = view.bounds
        guard bounds.width > 0, bounds.height > 0,
              let rep = view.bitmapImageRepForCachingDisplay(in: bounds) else { return false }
        view.cacheDisplay(in: bounds, to: rep)
        guard let data = rep.representation(using: .png, properties: [:]) else { return false }
        do {
            try data.write(to: url, options: .atomic)
            return true
        } catch {
            return false
        }
    }
}
