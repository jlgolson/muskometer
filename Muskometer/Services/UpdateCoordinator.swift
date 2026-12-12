/// Sparkle owns update scheduling, downloads, and the manual check UI.
@MainActor
struct UpdateCoordinator {
    private let settings: AppSettings
    private let sparkleUpdater: any SparkleUpdating

    init(settings: AppSettings, sparkleUpdater: any SparkleUpdating) {
        self.settings = settings
        self.sparkleUpdater = sparkleUpdater
    }

    init(settings: AppSettings) {
        self.init(settings: settings, sparkleUpdater: SystemSparkleUpdater.shared)
    }

    func start() {
        sparkleUpdater.start()
        sparkleUpdater.automaticallyChecksForUpdates = settings.notifyOfAvailableUpdates
    }

    func stop() {
        sparkleUpdater.automaticallyChecksForUpdates = false
    }

    func checkNow() {
        sparkleUpdater.checkForUpdates()
    }
}
