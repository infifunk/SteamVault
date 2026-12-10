import Foundation

/// iOS and app containers do not guarantee applicationWillTerminate is called.
/// In particular, LiveContainer can end an app process without that callback.
/// A missing clean-termination marker is therefore not reliable evidence of a
/// crash and must never be promoted into a crash report.
enum SVCrashLog {
    private static let markerName = "SV-session-active.marker"
    private static let logName = "SVcrash-log.txt"

    private static var documents: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }
    private static var marker: URL { documents.appendingPathComponent(markerName) }
    static var logURL: URL { documents.appendingPathComponent(logName) }

    /// Legacy reports are retained for manual export, but a stale session marker
    /// alone no longer creates a new report or triggers the crash alert.
    static var hasCrashLog: Bool { FileManager.default.fileExists(atPath: logURL.path) }

    static func beginSession() {
        // Do not infer a crash from a missing termination callback. LiveContainer,
        // iOS suspension, force-quit, and OS memory reclamation can all omit it.
        try? Data("active".utf8).write(to: marker, options: .atomic)
    }

    static func markCleanTermination() {
        try? FileManager.default.removeItem(at: marker)
    }
}
