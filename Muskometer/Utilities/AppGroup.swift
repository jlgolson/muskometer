import Foundation
import os

/// WidgetKit reads a single atomic file. The suite is only for migrating older versions.
struct AppGroup {
    private static let identifier = "group.org.muskometer.app"
    private static let logger = Logger(subsystem: "org.muskometer.app", category: "AppGroup")

    static let containerURL: URL? = {
        #if MUSKOMETER_TEST_HOST
        return nil
        #else
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil,
              NSClassFromString("XCTestCase") == nil else { return nil }
        return FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: identifier)
        #endif
    }()

    static var shared: AppGroup? {
        guard let containerURL else { return nil }
        return AppGroup(
            catalogURL: containerURL.appendingPathComponent("widget-catalog.json"),
            legacyDefaults: UserDefaults(suiteName: identifier)
        )
    }

    let catalogURL: URL
    let legacyDefaults: UserDefaults?

    func writeCatalogData(_ data: Data) -> Bool {
        do {
            try data.write(to: catalogURL, options: .atomic)
            return true
        } catch {
            Self.logger.error("App Group catalog write failed: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }
}
