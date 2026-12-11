import Foundation

enum AppURLs {
    /// Custom scheme used by WidgetKit taps to activate the menu bar app / popover.
    static let urlScheme = "muskometer"
    static let widgetOpen = URL(string: "\(urlScheme)://open")!

    static let website = URL(string: "https://muskometer.org")!
    /// Full disclaimer on GitHub (also linked from muskometer.org / GitHub Pages).
    static let disclaimer = URL(string: "https://github.com/jlgolson/muskometer/blob/main/docs/DISCLAIMER.md")!
    static let github = URL(string: "https://github.com/jlgolson/muskometer")!
    static let author = URL(string: "https://jordangolson.com")!
    static let contact = URL(string: "mailto:info@muskometer.org")!
    static let releasesLatest = URL(string: "https://github.com/jlgolson/muskometer/releases/latest")!

    static func isWidgetOpenURL(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased(), scheme == urlScheme else { return false }
        let host = (url.host ?? "").lowercased()
        let path = url.path.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        // Accept muskometer://open, muskometer://open/, muskometer:///open, bare muskometer://
        if host == "open" || path == "open" { return true }
        if host.isEmpty && path.isEmpty { return true }
        let absolute = url.absoluteString.lowercased()
        return absolute == "\(urlScheme)://" || absolute.hasPrefix("\(urlScheme):open")
    }

    /// Only open release links that point at this repo's GitHub release pages.
    static func isTrustedReleasePageURL(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased(), scheme == "https" else { return false }
        guard let host = url.host?.lowercased(), host == "github.com" else { return false }

        // Reject `.` / `..` / empty segments before any prefix check (path traversal).
        let segments = url.pathComponents.filter { $0 != "/" }
        guard !segments.isEmpty,
              segments.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." }) else {
            return false
        }
        guard segments.count >= 3,
              segments[0].caseInsensitiveCompare("jlgolson") == .orderedSame,
              segments[1].caseInsensitiveCompare("muskometer") == .orderedSame,
              segments[2].caseInsensitiveCompare("releases") == .orderedSame else {
            return false
        }
        // Allow only release pages: /releases/latest or /releases/tag/<tag>
        // (reject bare /releases, /releases/download/..., extra segments, empty tag).
        guard segments.count >= 4 else { return false }
        if segments[3].caseInsensitiveCompare("latest") == .orderedSame {
            return segments.count == 4
        }
        if segments[3].caseInsensitiveCompare("tag") == .orderedSame {
            return segments.count == 5 && !segments[4].isEmpty
        }
        return false
    }
}
