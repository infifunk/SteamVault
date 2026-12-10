import Foundation

/// Detects an app process that did not reach its normal termination callback.
/// The report is deliberately retained across successful launches and replaced
/// only when a later unexpected termination is detected.
enum SVCrashLog {
    private static let markerName = "SV-session-active.marker"
    private static let logName = "SVcrash-log.txt"

    private static var documents: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }
    private static var marker: URL { documents.appendingPathComponent(markerName) }
    static var logURL: URL { documents.appendingPathComponent(logName) }
    static var hasCrashLog: Bool { FileManager.default.fileExists(atPath: logURL.path) }

    static func beginSession() {
        let fm = FileManager.default
        if fm.fileExists(atPath: marker.path) {
            let timestamp = ISO8601DateFormatter().string(from: Date())
            let previousDiagnostics = SteamLog.isEnabled
                ? String(SteamLog.readLogs().suffix(250_000))
                : "Diagnostic logging was disabled during the previous session."
            let previousExportLog = SteamLog.isEnabled
                ? String(SteamLog.readLog(named: "GameExport-log.txt").suffix(250_000))
                : "Diagnostic logging was disabled during the previous session."
            let report = """
            SteamVault unexpected-termination report
            Detected: \(timestamp)
            App version: \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "unknown")
            Build: \(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "unknown")

            The previous app process ended without its normal termination callback.
            iOS does not expose the full system crash report to the app. This report
            records the unexpected termination detection and app diagnostic log context.

            Previous SteamVault diagnostics (last 250 KB):
            \(previousDiagnostics)

            Previous GameExport-log.txt (last 250 KB):
            \(previousExportLog)
            """
            // Replacing this file is intentional only when another abnormal
            // termination is detected. A normal launch never removes it.
            try? report.write(to: logURL, atomically: true, encoding: .utf8)
        }
        try? Data("active".utf8).write(to: marker, options: .atomic)
    }

    static func markCleanTermination() {
        try? FileManager.default.removeItem(at: marker)
    }
}
