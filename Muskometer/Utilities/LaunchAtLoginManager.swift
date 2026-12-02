import Foundation
import ServiceManagement

enum LaunchAtLoginStatus {
    case notRegistered
    case enabled
    case requiresApproval
    case unavailable
}

protocol LaunchAtLoginManaging {
    var status: LaunchAtLoginStatus { get }
    var isEnabled: Bool { get }
    func setEnabled(_ enabled: Bool) throws
}

extension LaunchAtLoginManaging {
    // Compatibility for clients that expose only the original Boolean status.
    var status: LaunchAtLoginStatus { isEnabled ? .enabled : .notRegistered }
}

struct LaunchAtLoginManager: LaunchAtLoginManaging {
    static let shared = LaunchAtLoginManager()

    var status: LaunchAtLoginStatus {
        Self.mapStatus(SMAppService.mainApp.status)
    }

    var isEnabled: Bool { status == .enabled }

    func setEnabled(_ enabled: Bool) throws {
        if enabled {
            try SMAppService.mainApp.register()
        } else {
            try SMAppService.mainApp.unregister()
        }
    }

    /// Maps `SMAppService.mainApp` status into app-facing states.
    ///
    /// For the main app as a login item, macOS commonly returns `.notFound`
    /// when the app is simply not registered — including after the user
    /// deletes it under System Settings → Login Items — rather than
    /// `.notRegistered`. Treat that as registerable "off", not a hard
    /// installation failure. Keep `.unavailable` for truly unknown statuses.
    static func mapStatus(_ status: SMAppService.Status) -> LaunchAtLoginStatus {
        switch status {
        case .notRegistered, .notFound:
            return .notRegistered
        case .enabled:
            return .enabled
        case .requiresApproval:
            return .requiresApproval
        @unknown default:
            return .unavailable
        }
    }

    static func reconcile(with settings: AppSettings) {
        settings.syncLaunchAtLoginFromService()
    }
}
