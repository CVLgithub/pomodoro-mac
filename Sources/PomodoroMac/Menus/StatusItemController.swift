import AppKit
import PomodoroCore

/// Top-right macOS Menu Bar integration (`NSStatusItem`):
/// - Live template progress ring & tabular monospaced countdown / stopwatch / daily goal text
/// - Left-click toggles the rich interactive `MenuBarPopoverViewController`
/// - Right-click opens an instant native `NSMenu` with one-click controls & task launchers
final class StatusItemController: NSObject {
    private let state: AppState
    private unowned let window: MainWindowController

    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let popover = NSPopover()
    let popoverController: MenuBarPopoverViewController
    private var clickOutsideMonitor: Any?

    init(state: AppState, window: MainWindowController) {
        self.state = state
        self.window = window
        self.popoverController = MenuBarPopoverViewController(state: state)
        super.init()

        statusItem.autosaveName = "de.cvl.pomodoro-mac.menubar"
        if let button = statusItem.button {
            button.imagePosition = .imageLeading
            button.font = PomodoroTypography.menuBarClock
            button.target = self
            button.action = #selector(statusItemClicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }

        popover.behavior = .transient
        popover.animates = true
        popover.contentViewController = popoverController
        popoverController.onOpenMainWindow = { [weak self] dest in
            guard let self = self else { return }
            self.window.bringToFront()
            if let dest = dest { self.window.go(to: dest) }
        }
        popoverController.onClosePopover = { [weak self] in
            self?.closePopover()
        }

        let nc = NotificationCenter.default
        nc.addObserver(self, selector: #selector(updateStatusButton), name: .pomodoroDataDidChange, object: state)
        nc.addObserver(self, selector: #selector(updateStatusButton), name: .pomodoroTickDidFire, object: state)
        nc.addObserver(self, selector: #selector(updateStatusButton), name: .pomodoroTaskbarSettingDidChange, object: state)
        nc.addObserver(self, selector: #selector(updateStatusButton), name: .pomodoroThemeDidChange, object: state)

        updateStatusButton()
    }

    deinit {
        stopOutsideMonitor()
        NSStatusBar.system.removeStatusItem(statusItem)
    }

    // MARK: - Status Button Rendering

    @objc func updateStatusButton() {
        guard let button = statusItem.button else { return }
        let pres = state.menuBarPresentation()

        let image = VectorIcons.menuBarIcon(for: pres.iconKind)
        if button.image !== image {
            button.image = image
        }

        if button.title != pres.statusTitle {
            let attr = NSAttributedString(string: pres.statusTitle, attributes: [
                .font: PomodoroTypography.menuBarClock
            ])
            button.attributedTitle = attr
        }

        if button.toolTip != pres.toolTip {
            button.toolTip = pres.toolTip
            button.setAccessibilityLabel(pres.toolTip)
        }
    }

    // MARK: - Popover Toggle & Click Handling

    @objc private func statusItemClicked(_ sender: NSStatusBarButton) {
        let event = NSApp.currentEvent
        let isRightClick = event?.type == .rightMouseUp
            || (event?.type == .leftMouseUp && event?.modifierFlags.contains(.control) == true)

        if isRightClick {
            closePopover()
            showContextMenu()
        } else {
            togglePopover()
        }
    }

    func togglePopover() {
        if popover.isShown {
            closePopover()
        } else {
            openPopover()
        }
    }

    func openPopover() {
        guard let button = statusItem.button else { return }
        popover.appearance = NSAppearance(named: state.palette.isDark ? .darkAqua : .aqua)
        popoverController.syncActiveTabToRunningState()
        popoverController.refresh()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
        startOutsideMonitor()
    }

    func closePopover() {
        if popover.isShown {
            popover.performClose(nil)
        }
        stopOutsideMonitor()
    }

    private func startOutsideMonitor() {
        stopOutsideMonitor()
        clickOutsideMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            self?.closePopover()
        }
    }

    private func stopOutsideMonitor() {
        if let monitor = clickOutsideMonitor {
            NSEvent.removeMonitor(monitor)
            clickOutsideMonitor = nil
        }
    }

    // MARK: - Right-Click Quick Context Menu

    private func showContextMenu() {
        let menu = buildContextMenu()
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    func buildContextMenu() -> NSMenu {
        let ts = state.timerState
        let sw = state.stopwatchState
        let todayStr = PomodoroDate.formatMinutesLong(state.todayFocusMinutes())

        // Status summary
        var headerGroup: [NSMenuItem] = [
            .note("Heute: \(todayStr)\(state.isDemoMode ? " (Demo)" : "")")
        ]
        if ts.status != .idle {
            let rem = PomodoroDate.formatDurationClock(TimerEngine.remainingSeconds(for: ts))
            headerGroup.insert(.note("\(ts.activeMode.label): \(rem)"), at: 0)
        } else if sw.status == .running {
            let el = PomodoroDate.formatElapsedClock(StopwatchEngine.totalActiveSeconds(sw))
            headerGroup.insert(.note("Stoppuhr (\(sw.phase.label)): \(el)"), at: 0)
        }

        // Timer quick controls
        let startPauseTitle = ts.status == .running ? "Timer pausieren" : (ts.status == .paused ? "Timer fortsetzen" : "Fokus-Timer starten")
        var timerGroup: [NSMenuItem] = [
            CommandItem(startPauseTitle) { [weak self] in self?.state.startOrToggleTimer() }
        ]
        if ts.status != .idle {
            timerGroup.append(CommandItem("+5 Minuten verlängern") { [weak self] in self?.state.extendTimer(minutes: 5) })
            timerGroup.append(CommandItem(ts.activeMode == .focus ? "Beenden & Speichern" : "Pause überspringen") { [weak self] in
                self?.state.finishTimerNow(saveFocus: true)
            })
            timerGroup.append(CommandItem("Timer zurücksetzen") { [weak self] in self?.state.resetTimer() })
        } else {
            let modeMenu = NSMenu(title: "Modus wechseln", groups: [
                TimerMode.allCases.map { mode in
                    let item = CommandItem(mode.label) { [weak self] in self?.state.setTimerMode(mode) }
                    item.setChecked(ts.activeMode == mode)
                    return item
                }
            ])
            timerGroup.append(NSMenuItem(submenu: modeMenu))
        }

        // Stopwatch quick controls
        var swGroup: [NSMenuItem] = []
        if sw.status == .idle {
            swGroup.append(CommandItem("Stoppuhr starten") { [weak self] in self?.state.startStopwatch() })
        } else {
            swGroup.append(CommandItem(sw.phase == .active ? "Stoppuhr pausieren" : "Stoppuhr fortsetzen") { [weak self] in
                self?.state.switchStopwatchPhase()
            })
            swGroup.append(CommandItem("Stoppuhr beenden & speichern") { [weak self] in
                self?.state.stopStopwatch()
            })
        }

        // Quick-start today's tasks submenu
        let openTasks = state.todayOpenTasks()
        var tasksGroup: [NSMenuItem] = []
        if !openTasks.isEmpty {
            let taskItems = openTasks.prefix(8).map { task in
                CommandItem("▶ \(task.title)") { [weak self] in
                    self?.state.startFocusOnTask(task.id)
                }
            }
            tasksGroup.append(NSMenuItem(submenu: NSMenu(title: "Fokus auf Aufgabe starten", groups: [taskItems])))
        }

        // Menüleisten-Anzeigemodus submenu
        let displayItems = MenuBarDisplayMode.allCases.map { mode -> NSMenuItem in
            let item = CommandItem(mode.label) { [weak self] in
                self?.state.updateSettings { $0.menuBarDisplayMode = mode }
            }
            item.setChecked(state.settings.menuBarDisplayMode == mode)
            return item
        }
        let displaySubmenu = NSMenuItem(submenu: NSMenu(title: "Menüleisten-Anzeige", groups: [displayItems]))

        let appGroup: [NSMenuItem] = [
            displaySubmenu,
            CommandItem("Jetzt synchronisieren") { [weak self] in self?.state.syncNow() },
            CommandItem("Pomodoro öffnen") { [weak self] in self?.window.bringToFront() },
            CommandItem("Einstellungen…") { [weak self] in
                self?.window.bringToFront()
                self?.window.go(to: .settings)
            },
            CommandItem("Pomodoro beenden") { NSApp.terminate(nil) }
        ]

        return NSMenu(title: "Pomodoro", groups: [headerGroup, timerGroup, swGroup, tasksGroup, appGroup])
    }
}
