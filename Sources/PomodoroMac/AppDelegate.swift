import AppKit
import PomodoroCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var state: AppState!
    private var mainWindowController: MainWindowController?
    private var statusItemController: StatusItemController?
    private var dockController: DockIntegrationController?
    private var mainMenuController: MainMenuController?
    private let hotKeys = GlobalHotKeyManager()

    func applicationDidFinishLaunching(_ notification: Notification) {
        let screenshotDir = argumentValue(after: "--render-demo-screenshots")
        let isScreenshotRun = screenshotDir != nil
        state = AppState(inMemoryDemo: isScreenshotRun)

        let windowController = MainWindowController(state: state)
        mainWindowController = windowController

        let dock = DockIntegrationController(state: state, window: windowController)
        dockController = dock

        windowController.onWindowVisibilityDidChange = { [weak dock] visible in
            dock?.updateActivationPolicy(mainWindowVisible: visible)
        }

        let menuController = MainMenuController(
            state: state,
            windowProvider: { [weak self] in self?.mainWindowController },
            togglePopover: { [weak self] in self?.statusItemController?.togglePopover() }
        )
        mainMenuController = menuController
        menuController.install()

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(taskbarSettingsDidChange),
            name: .pomodoroTaskbarSettingDidChange,
            object: state
        )

        updateStatusItem()
        updateHotKeys()

        if let dirPath = screenshotDir {
            let outputURL = URL(fileURLWithPath: dirPath, isDirectory: true)
            let popView = statusItemController?.popoverController.view
            windowController.captureDemoScreenshots(to: outputURL, popoverView: popView) { ok in
                exit(ok ? 0 : 1)
            }
            return
        }

        windowController.bringToFront()
        AppUpdater.shared.start()
        if !state.isDemoMode && !(state.userId ?? "").isEmpty {
            state.syncNow(silent: true)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        hotKeys.unregister()
    }

    /// Keeps running in the menu bar when the main window is closed, so timers, stopwatch,
    /// live sync, and notifications continue uninterrupted.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return statusItemController == nil && argumentValue(after: "--render-demo-screenshots") == nil
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            mainWindowController?.bringToFront()
        }
        return true
    }

    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        dockController?.makeDockMenu()
    }

    @objc private func taskbarSettingsDidChange() {
        updateStatusItem()
        updateHotKeys()
        dockController?.updateDockTile()
        dockController?.updateActivationPolicy(mainWindowVisible: mainWindowController?.isShown == true)

        // Never leave the app completely invisible without both menu bar item and window.
        if statusItemController == nil && mainWindowController?.isShown != true {
            mainWindowController?.bringToFront()
        }
    }

    private func updateStatusItem() {
        guard state.settings.showMenuBarItem, let window = mainWindowController else {
            statusItemController = nil
            return
        }
        if statusItemController == nil {
            statusItemController = StatusItemController(state: state, window: window)
        }
    }

    private func updateHotKeys() {
        guard argumentValue(after: "--render-demo-screenshots") == nil else {
            hotKeys.setEnabled(false)
            return
        }
        hotKeys.onTogglePopover = { [weak self] in
            if let status = self?.statusItemController {
                status.togglePopover()
            } else {
                self?.mainWindowController?.bringToFront()
            }
        }
        hotKeys.onStartPause = { [weak self] in
            guard let self = self else { return }
            if self.state.timerState.status == .idle && self.state.stopwatchState.status == .running {
                self.state.switchStopwatchPhase()
            } else {
                self.state.startOrToggleTimer()
            }
        }
        hotKeys.setEnabled(state.settings.globalHotkeysEnabled)
    }

    private func argumentValue(after flag: String) -> String? {
        let args = CommandLine.arguments
        guard let idx = args.firstIndex(of: flag), idx + 1 < args.count else { return nil }
        return args[idx + 1]
    }
}
