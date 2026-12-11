import Foundation

/// Shared container for the menu bar app and WidgetKit extension.
enum AppGroup {
    static let identifier = "group.org.muskometer.app"

    /// App Group suite when available; falls back to a process-local suite for
    /// unsigned/test hosts that cannot resolve the group container.
    static var sharedDefaults: UserDefaults {
        if let suite = UserDefaults(suiteName: identifier) {
            return suite
        }
        return UserDefaults(suiteName: "org.muskometer.app.widget-fallback")
            ?? .standard
    }
}
