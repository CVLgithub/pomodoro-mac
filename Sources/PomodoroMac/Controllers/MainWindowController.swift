import AppKit
import PomodoroCore

enum SidebarDestination: String, CaseIterable {
    case stopwatch
    case timer
    case tasks
    case stats
    case settings

    var title: String {
        switch self {
        case .stopwatch: return "Stoppuhr"
        case .timer: return "Timer"
        case .tasks: return "Aufgaben"
        case .stats: return "Statistik"
        case .settings: return "Einstellungen"
        }
    }

    var icon: VectorIcons.Name {
        switch self {
        case .stopwatch: return .stopwatch
        case .timer: return .timer
        case .tasks: return .tasks
        case .stats: return .stats
        case .settings: return .settings
        }
    }
}

/// Primary macOS application window styled 1:1 after the Pomodoro Web App:
/// - Full-bleed `AmbientBackdropView` with the active Farbwelt's three radial glows
/// - Centered single-column content container (`maxWidth: 520`)
/// - Floating bottom `GlassTabBarView` (4-tab glass pill + detached circular Settings button)
final class MainWindowController: NSWindowController, NSWindowDelegate {
    private let state: AppState
    private var destination: SidebarDestination = .timer

    private let backdropView = AmbientBackdropView()
    private let contentHost = NSView()
    private let tabBar = GlassTabBarView()

    // Floating toast pill
    private let toastCard = GlassCardView(cornerRadius: 20)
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
            contentRect: NSRect(x: 0, y: 0, width: 560, height: 780),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        win.title = "Pomodoro"
        win.titlebarAppearsTransparent = true
        win.titleVisibility = .hidden
        win.minSize = NSSize(width: 440, height: 640)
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

        contentHost.translatesAutoresizingMaskIntoConstraints = false
        backdropView.addSubview(contentHost)

        tabBar.onSelect = { [weak self] dest in
            self?.go(to: dest)
        }
        backdropView.addSubview(tabBar)

        toastCard.translatesAutoresizingMaskIntoConstraints = false
        toastCard.isHidden = true
        toastLabel.font = PomodoroTypography.bodyMedium
        toastLabel.translatesAutoresizingMaskIntoConstraints = false
        toastCard.addSubview(toastLabel)
        backdropView.addSubview(toastCard)

        let preferredContentWidth = contentHost.widthAnchor.constraint(equalToConstant: 520)
        preferredContentWidth.priority = .defaultHigh

        let preferredTabWidth = tabBar.widthAnchor.constraint(equalToConstant: 488)
        preferredTabWidth.priority = .defaultHigh

        NSLayoutConstraint.activate([
            contentHost.centerXAnchor.constraint(equalTo: backdropView.centerXAnchor),
            contentHost.topAnchor.constraint(equalTo: backdropView.topAnchor, constant: 28),
            contentHost.bottomAnchor.constraint(equalTo: tabBar.topAnchor, constant: -4),
            contentHost.leadingAnchor.constraint(greaterThanOrEqualTo: backdropView.leadingAnchor, constant: 8),
            contentHost.trailingAnchor.constraint(lessThanOrEqualTo: backdropView.trailingAnchor, constant: -8),
            contentHost.widthAnchor.constraint(lessThanOrEqualToConstant: 520),
            preferredContentWidth,

            tabBar.centerXAnchor.constraint(equalTo: backdropView.centerXAnchor),
            tabBar.bottomAnchor.constraint(equalTo: backdropView.bottomAnchor, constant: -16),
            tabBar.leadingAnchor.constraint(greaterThanOrEqualTo: backdropView.leadingAnchor, constant: 16),
            tabBar.trailingAnchor.constraint(lessThanOrEqualTo: backdropView.trailingAnchor, constant: -16),
            tabBar.widthAnchor.constraint(lessThanOrEqualToConstant: 488),
            preferredTabWidth,

            toastCard.centerXAnchor.constraint(equalTo: backdropView.centerXAnchor),
            toastCard.bottomAnchor.constraint(equalTo: tabBar.topAnchor, constant: -14),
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
        tabBar.selected = next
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
        refreshCurrentView()
    }

    @objc private func handleTick() {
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
        tabBar.palette = p
        tabBar.isGlassEnabled = state.settings.glassEffectsEnabled
        refreshCurrentView()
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
        window?.setFrame(NSRect(x: 100, y: 100, width: 560, height: 780), display: true)
        window?.orderFrontRegardless()

        state.startOrToggleTimer()

        let captures: [(String, PomodoroThemeName, SidebarDestination)] = [
            ("01-timer-nebel.png", .nebel, .timer),
            ("02-timer-glut.png", .glut, .timer),
            ("03-stopwatch-graphit.png", .graphit, .stopwatch),
            ("04-tasks-nebel.png", .nebel, .tasks),
            ("05-stats-wald.png", .wald, .stats),
            ("06-settings-nebel.png", .nebel, .settings)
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

        if let pop = popoverView {
            state.updateSettings { $0.theme = .nebel }
            let host = NSWindow(
                contentRect: NSRect(x: 120, y: 120, width: 348, height: 508),
                styleMask: [.borderless],
                backing: .buffered,
                defer: false
            )
            host.appearance = NSAppearance(named: .aqua)
            host.contentView = pop
            pop.frame = NSRect(x: 0, y: 0, width: 348, height: 508)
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
