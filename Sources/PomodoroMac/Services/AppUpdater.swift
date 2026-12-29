import AppKit
import Sparkle

/// Sparkle 2.9.6 updater controller (last version supporting macOS 10.15 Catalina).
final class AppUpdater: NSObject {
    static let shared = AppUpdater()
    static let didChange = Notification.Name("de.cvl.pomodoro-mac.updaterDidChange")

    private var controller: SPUStandardUpdaterController?

    var isAvailable: Bool { controller != nil }
    var lastCheck: Date? { controller?.updater.lastUpdateCheckDate }

    var checksByItself: Bool {
        get { controller?.updater.automaticallyChecksForUpdates ?? false }
        set {
            controller?.updater.automaticallyChecksForUpdates = newValue
            tellChange()
        }
    }

    var installsByItself: Bool {
        get { controller?.updater.automaticallyDownloadsUpdates ?? false }
        set {
            controller?.updater.automaticallyDownloadsUpdates = newValue
            tellChange()
        }
    }

    func start() {
        guard controller == nil, Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") != nil else { return }
        let new = SPUStandardUpdaterController(startingUpdater: false, updaterDelegate: self, userDriverDelegate: nil)
        do {
            try new.updater.start()
            controller = new
        } catch {
            NSLog("Updates sind nicht verfügbar: %@", error.localizedDescription)
        }
        tellChange()
    }

    func check() {
        controller?.updater.checkForUpdates()
    }

    private func tellChange() {
        NotificationCenter.default.post(name: Self.didChange, object: self)
    }
}

extension AppUpdater: SPUUpdaterDelegate {
    func updater(_ updater: SPUUpdater, didFinishUpdateCycleFor updateCheck: SPUUpdateCheck, error: Error?) {
        tellChange()
    }
}
