import Foundation
import Sparkle

/// Thin wrapper around Sparkle so `UpdateCoordinator` can stay testable without linking UI.
@MainActor
protocol SparkleUpdating: AnyObject {
    func start()
    func checkForUpdates()
    var automaticallyChecksForUpdates: Bool { get set }
}

/// Production Sparkle driver for signed + notarized Developer ID builds.
@MainActor
final class SystemSparkleUpdater: NSObject, SparkleUpdating, SPUUpdaterDelegate {
    static let shared = SystemSparkleUpdater()

    private var controller: SPUStandardUpdaterController?
    private var started = false

    func start() {
        guard !started else { return }
        // startingUpdater: false — UpdateCoordinator owns when checks run based on settings.
        controller = SPUStandardUpdaterController(
            startingUpdater: false,
            updaterDelegate: self,
            userDriverDelegate: nil
        )
        do {
            try controller?.updater.start()
            started = true
        } catch {
            // Feed/key misconfiguration should not crash launch; Settings still offers a manual check.
            NSLog("Sparkle failed to start: \(error.localizedDescription)")
        }
    }

    func checkForUpdates() {
        start()
        controller?.checkForUpdates(nil)
    }

    var automaticallyChecksForUpdates: Bool {
        get {
            start()
            return controller?.updater.automaticallyChecksForUpdates ?? false
        }
        set {
            start()
            controller?.updater.automaticallyChecksForUpdates = newValue
        }
    }
}
