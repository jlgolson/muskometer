import Foundation
import os

/// Shared container for the menu bar app and WidgetKit extension.
///
/// App Groups require an **explicit** Mac App ID + App Groups capability on the
/// provisioning profile. A wildcard “Mac Team Provisioning Profile: *” can
/// codesign `com.apple.security.application-groups` into the binary while the
/// profile itself omits that entitlement — then `UserDefaults(suiteName:)` and
/// group-container writes do not persist across processes.
enum AppGroup {
    static let identifier = "group.org.muskometer.app"
    static let catalogFileName = "widget-catalog.json"
    /// Keep in sync with `WidgetBridge.catalogKey` / `legacyPayloadKey`.
    static let catalogDefaultsKey = "widgetCatalog"
    static let legacyCatalogDefaultsKey = "widgetSharedPayload"

    private static let logger = Logger(subsystem: "org.muskometer.app", category: "AppGroup")

    /// True when the security application-group container resolves (profile must
    /// also authorize the group for cross-process reads to succeed).
    static var containerURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: identifier)
    }

    /// App Group suite when the container resolves; otherwise a process-local suite
    /// used only for unit tests / unsigned hosts (never shared with WidgetKit).
    static var sharedDefaults: UserDefaults {
        if containerURL != nil, let suite = UserDefaults(suiteName: identifier) {
            return suite
        }
        return UserDefaults(suiteName: "org.muskometer.app.widget-fallback")
            ?? .standard
    }

    static var catalogFileURL: URL? {
        containerURL?.appendingPathComponent(catalogFileName)
    }

    /// Writes bytes into the App Group container. Returns `false` when the
    /// container is missing or the write fails (typical when the provisioning
    /// profile lacks `com.apple.security.application-groups`).
    @discardableResult
    static func writeCatalogData(_ data: Data) -> Bool {
        guard let url = catalogFileURL else {
            logger.error("App Group container unavailable for \(identifier, privacy: .public) — enable App Groups on explicit App IDs (see docs/DEVELOPING.md)")
            return false
        }
        do {
            try data.write(to: url, options: [.atomic])
            // Mirror into the suite for tools that inspect Preferences; file is source of truth.
            sharedDefaults.set(data, forKey: catalogDefaultsKey)
            sharedDefaults.removeObject(forKey: legacyCatalogDefaultsKey)
            sharedDefaults.synchronize()
            return true
        } catch {
            logger.error("App Group catalog write failed: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }

    static func readCatalogData() -> Data? {
        if let url = catalogFileURL,
           let data = try? Data(contentsOf: url),
           !data.isEmpty {
            return data
        }
        return sharedDefaults.data(forKey: catalogDefaultsKey)
            ?? sharedDefaults.data(forKey: legacyCatalogDefaultsKey)
    }

    /// Best-effort probe used by diagnostics / tests.
    static func probeSharedContainer() -> AppGroupProbeResult {
        guard let container = containerURL else {
            return AppGroupProbeResult(containerResolved: false, catalogWritable: false, catalogURL: nil)
        }
        let probe = container.appendingPathComponent(".muskometer-write-probe")
        let ok: Bool
        do {
            try Data("ok".utf8).write(to: probe, options: [.atomic])
            try? FileManager.default.removeItem(at: probe)
            ok = true
        } catch {
            ok = false
        }
        return AppGroupProbeResult(
            containerResolved: true,
            catalogWritable: ok,
            catalogURL: catalogFileURL
        )
    }
}

struct AppGroupProbeResult: Equatable, Sendable {
    var containerResolved: Bool
    var catalogWritable: Bool
    var catalogURL: URL?
}
