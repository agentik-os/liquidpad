import AppKit
import Sparkle

/// Auto-updates via Sparkle. Reads `SUFeedURL` + `SUPublicEDKey` from the Info.plist,
/// checks on a schedule, and downloads + installs signed updates. Also surfaces
/// whether an update is waiting so the UI can show a "tap to update" indicator.
final class Updater: NSObject, SPUUpdaterDelegate {
    static let shared = Updater()

    var controller: SPUStandardUpdaterController!
    /// True once Sparkle has found a newer version on the feed.
    private(set) var updateAvailable = false
    private(set) var latestVersion: String?
    /// Fired (on main) when the available-update state changes, so the bar can refresh.
    var onAvailabilityChanged: (() -> Void)?

    private override init() {
        super.init()
        controller = SPUStandardUpdaterController(startingUpdater: true,
                                                  updaterDelegate: self,
                                                  userDriverDelegate: nil)
    }

    /// User-initiated check (the update button / Settings): shows UI, downloads + installs.
    func checkForUpdates() { controller.updater.checkForUpdates() }

    // MARK: SPUUpdaterDelegate
    func updater(_ updater: SPUUpdater, didFindValidUpdate item: SUAppcastItem) {
        updateAvailable = true
        latestVersion = item.displayVersionString
        DispatchQueue.main.async { self.onAvailabilityChanged?() }
    }
    func updaterDidNotFindUpdate(_ updater: SPUUpdater) {
        if updateAvailable { updateAvailable = false; DispatchQueue.main.async { self.onAvailabilityChanged?() } }
    }

    static var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }
}
