import AppKit
import PomodoroCore

/// macOS Dock integration:
/// - Live Dock tile badge (`remainingTime`, `todayFocus`, or `off`)
/// - Dynamic Dock right-click context menu (`applicationDockMenu`)
/// - Optional pure menu-bar mode (`hideDockIconWhenClosed`)
final class DockIntegrationController: NSObject {
    private let state: AppState
    private unowned let window: MainWindowController

    init(state: AppState, window: MainWindowController) {
        self.state = state
        self.window = window
        super.init()

        let nc = NotificationCenter.default
        nc.addObserver(self, selector: #selector(updateDockTile), name: .pomodoroDataDidChange, object: state)
        nc.addObserver(self, selector: #selector(updateDockTile), name: .pomodoroTickDidFire, object: state)
        nc.addObserver(self, selector: #selector(updateDockTile), name: .pomodoroTaskbarSettingDidChange, object: state)

        updateDockTile()
    }

    @objc func updateDockTile() {
        let pres = state.menuBarPresentation()
        let badge = pres.dockBadge.isEmpty ? nil : pres.dockBadge
        if NSApp.dockTile.badgeLabel != badge {
            NSApp.dockTile.badgeLabel = badge
            NSApp.dockTile.display()
        }
    }

    func updateActivationPolicy(mainWindowVisible: Bool) {
        let hideInDock = state.settings.showMenuBarItem && state.settings.hideDockIconWhenClosed && !mainWindowVisible
        let targetPolicy: NSApplication.ActivationPolicy = hideInDock ? .accessory : .regular
        if NSApp.activationPolicy() != targetPolicy {
            NSApp.setActivationPolicy(targetPolicy)
        }
    }

    func makeDockMenu() -> NSMenu {
        let ts = state.timerState
        let sw = state.stopwatchState
        let today = PomodoroDate.formatMinutesLong(state.todayFocusMinutes())

        var statusGroup: [NSMenuItem] = [.note("Heute: \(today)")]
        if ts.status != .idle {
            let rem = PomodoroDate.formatDurationClock(TimerEngine.remainingSeconds(for: ts))
            statusGroup.insert(.note("\(ts.activeMode.label): \(rem)"), at: 0)
        }

        let startPauseTitle = ts.status == .running ? "Timer pausieren" : (ts.status == .paused ? "Timer fortsetzen" : "Timer starten")
        var controls: [NSMenuItem] = [
            CommandItem(startPauseTitle) { [weak self] in self?.state.startOrToggleTimer() }
        ]
        if ts.status != .idle {
            controls.append(CommandItem("+5 Minuten") { [weak self] in self?.state.extendTimer(minutes: 5) })
            controls.append(CommandItem(ts.activeMode == .focus ? "Beenden & Speichern" : "Pause überspringen") { [weak self] in
                self?.state.finishTimerNow(saveFocus: true)
            })
        }
        if sw.status == .idle {
            controls.append(CommandItem("Stoppuhr starten") { [weak self] in self?.state.startStopwatch() })
        } else {
            controls.append(CommandItem(sw.phase == .active ? "Stoppuhr pausieren" : "Stoppuhr fortsetzen") { [weak self] in
                self?.state.switchStopwatchPhase()
            })
            controls.append(CommandItem("Stoppuhr beenden & speichern") { [weak self] in
                self?.state.stopStopwatch()
            })
        }

        let nav: [NSMenuItem] = SidebarDestination.allCases.map { dest in
            CommandItem(dest.title) { [weak self] in
                self?.window.bringToFront()
                self?.window.go(to: dest)
            }
        }

        return NSMenu(title: "Pomodoro Dock", groups: [statusGroup, controls, nav])
    }
}
