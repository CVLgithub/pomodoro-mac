import AppKit
import PomodoroCore

/// Native German macOS application menu bar (`Pomodoro`, `Ablage`, `Bearbeiten`, `Timer`, `Stoppuhr`, `Gehe zu`, `Ansicht`, `Fenster`, `Hilfe`).
final class MainMenuController {
    private let state: AppState
    private let windowProvider: () -> MainWindowController?
    private let togglePopover: () -> Void

    init(state: AppState, windowProvider: @escaping () -> MainWindowController?, togglePopover: @escaping () -> Void) {
        self.state = state
        self.windowProvider = windowProvider
        self.togglePopover = togglePopover
    }

    func install() {
        let mainMenu = NSMenu()
        mainMenu.addItem(NSMenuItem(submenu: buildAppMenu()))
        mainMenu.addItem(NSMenuItem(submenu: buildFileMenu()))
        mainMenu.addItem(NSMenuItem(submenu: buildEditMenu()))
        mainMenu.addItem(NSMenuItem(submenu: buildTimerMenu()))
        mainMenu.addItem(NSMenuItem(submenu: buildStopwatchMenu()))
        mainMenu.addItem(NSMenuItem(submenu: buildGoMenu()))
        mainMenu.addItem(NSMenuItem(submenu: buildViewMenu()))
        mainMenu.addItem(NSMenuItem(submenu: buildWindowMenu()))
        NSApp.mainMenu = mainMenu
    }

    private func buildAppMenu() -> NSMenu {
        let about = NSMenuItem(title: "Über Pomodoro", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        let checkUpdates = CommandItem("Nach Updates suchen…", when: { AppUpdater.shared.isAvailable }) {
            AppUpdater.shared.check()
        }
        let prefs = CommandItem("Einstellungen…", key: ",") { [weak self] in
            self?.windowProvider()?.bringToFront()
            self?.windowProvider()?.go(to: .settings)
        }
        let hide = NSMenuItem(title: "Pomodoro ausblenden", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        let hideOthers = NSMenuItem(title: "Andere ausblenden", action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h")
        hideOthers.keyEquivalentModifierMask = [.command, .option]
        let showAll = NSMenuItem(title: "Alle einblenden", action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: "")
        let quit = NSMenuItem(title: "Pomodoro beenden", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        return NSMenu(title: "Pomodoro", groups: [[about, checkUpdates], [prefs], [hide, hideOthers, showAll], [quit]])
    }

    private func buildFileMenu() -> NSMenu {
        let newTask = CommandItem("Neue Aufgabe", key: "n") { [weak self] in
            self?.windowProvider()?.focusQuickAddTask()
        }
        let sync = CommandItem("Jetzt synchronisieren", key: "r") { [weak self] in
            self?.state.syncNow()
        }
        let close = NSMenuItem(title: "Fenster schließen", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        return NSMenu(title: "Ablage", groups: [[newTask, sync], [close]])
    }

    private func buildEditMenu() -> NSMenu {
        let undo = NSMenuItem(title: "Widerrufen", action: Selector(("undo:")), keyEquivalent: "z")
        let redo = NSMenuItem(title: "Wiederholen", action: Selector(("redo:")), keyEquivalent: "Z")
        let cut = NSMenuItem(title: "Ausschneiden", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        let copy = NSMenuItem(title: "Kopieren", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        let paste = NSMenuItem(title: "Einsetzen", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        let selectAll = NSMenuItem(title: "Alles auswählen", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        return NSMenu(title: "Bearbeiten", groups: [[undo, redo], [cut, copy, paste, selectAll]])
    }

    private func buildTimerMenu() -> NSMenu {
        let startPause = CommandItem("Start / Pause", key: "\r", modifiers: [.command], update: { [weak self] item in
            guard let status = self?.state.timerState.status else { return }
            item.title = status == .running ? "Pause" : (status == .paused ? "Weiter" : "Start")
        }) { [weak self] in
            self?.state.startOrToggleTimer()
        }
        let extend = CommandItem("+5 Minuten verlängern", key: "+", modifiers: [.command, .option], when: { [weak self] in
            self?.state.timerState.status != .idle
        }) { [weak self] in
            self?.state.extendTimer(minutes: 5)
        }
        let finish = CommandItem("Beenden & Speichern", key: ".", modifiers: [.command, .shift], when: { [weak self] in
            self?.state.timerState.status != .idle
        }) { [weak self] in
            self?.state.finishTimerNow(saveFocus: true)
        }
        let reset = CommandItem("Zurücksetzen", key: "\u{8}", modifiers: [.command, .option], when: { [weak self] in
            self?.state.timerState.status != .idle
        }) { [weak self] in
            self?.state.resetTimer()
        }

        let modes = TimerMode.allCases.map { mode in
            CommandItem(mode.label, when: { [weak self] in
                self?.state.timerState.status == .idle
            }, update: { [weak self] item in
                item.setChecked(self?.state.timerState.activeMode == mode)
            }) { [weak self] in
                self?.state.setTimerMode(mode)
            }
        }
        return NSMenu(title: "Timer", groups: [[startPause, extend, finish, reset], modes])
    }

    private func buildStopwatchMenu() -> NSMenu {
        let startOrPhase = CommandItem("Stoppuhr starten", update: { [weak self] item in
            guard let sw = self?.state.stopwatchState else { return }
            if sw.status == .idle {
                item.title = "Stoppuhr starten"
            } else {
                item.title = sw.phase == .active ? "Stoppuhr pausieren" : "Stoppuhr fortsetzen"
            }
        }) { [weak self] in
            guard let self = self else { return }
            if self.state.stopwatchState.status == .idle {
                self.state.startStopwatch()
            } else {
                self.state.switchStopwatchPhase()
            }
        }
        let stop = CommandItem("Stoppuhr beenden & speichern", when: { [weak self] in
            self?.state.stopwatchState.status == .running
        }) { [weak self] in
            self?.state.stopStopwatch()
        }
        return NSMenu(title: "Stoppuhr", groups: [[startOrPhase, stop]])
    }

    private func buildGoMenu() -> NSMenu {
        let items: [(SidebarDestination, String)] = [
            (.timer, "1"),
            (.stopwatch, "2"),
            (.tasks, "3"),
            (.stats, "4"),
            (.settings, "5")
        ]
        let nav = items.map { dest, key in
            CommandItem(dest.title, key: key) { [weak self] in
                self?.windowProvider()?.bringToFront()
                self?.windowProvider()?.go(to: dest)
            }
        }
        let showMain = CommandItem("Hauptfenster zeigen", key: "0", modifiers: [.command, .option]) { [weak self] in
            self?.windowProvider()?.bringToFront()
        }
        let pop = CommandItem("Menüleisten-Popover öffnen", key: "p", modifiers: [.command, .option]) { [weak self] in
            self?.togglePopover()
        }
        return NSMenu(title: "Gehe zu", groups: [nav, [showMain, pop]])
    }

    private func buildViewMenu() -> NSMenu {
        let themes = PomodoroThemeName.allCases.map { theme in
            CommandItem("Farbwelt: \(theme.label)", update: { [weak self] item in
                item.setChecked(self?.state.settings.theme == theme)
            }) { [weak self] in
                self?.state.updateSettings { $0.theme = theme }
            }
        }
        let glass = CommandItem("Glas-Effekte", key: "g", modifiers: [.command, .option], update: { [weak self] item in
            item.setChecked(self?.state.settings.glassEffectsEnabled == true)
        }) { [weak self] in
            self?.state.updateSettings { $0.glassEffectsEnabled.toggle() }
        }
        let menuBar = CommandItem("Symbol in der Menüleiste", update: { [weak self] item in
            item.setChecked(self?.state.settings.showMenuBarItem == true)
        }) { [weak self] in
            self?.state.updateSettings { $0.showMenuBarItem.toggle() }
        }
        let demo = CommandItem("Demo-Modus", update: { [weak self] item in
            item.setChecked(self?.state.isDemoMode == true)
        }) { [weak self] in
            guard let self = self else { return }
            self.state.setDemoMode(!self.state.isDemoMode)
        }
        return NSMenu(title: "Ansicht", groups: [themes, [glass, menuBar], [demo]])
    }

    private func buildWindowMenu() -> NSMenu {
        let minimize = NSMenuItem(title: "Im Dock ablegen", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        let zoom = NSMenuItem(title: "Zoomen", action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
        let menu = NSMenu(title: "Fenster", groups: [[minimize, zoom]])
        NSApp.windowsMenu = menu
        return menu
    }
}
