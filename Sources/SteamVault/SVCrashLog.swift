import Foundation

/// Records the active export independently of the app lifecycle. iOS does not
/// reliably call applicationWillTerminate, and it does not expose a definitive
/// jetsam reason to an app. A leftover export marker therefore means the
/// export was interrupted; the report deliberately does not claim a cause.
enum SVCrashLog {
    private static let markerName = "SV-export-active.json"
    private static let logName = "SVcrash-log.txt"

    private struct ExportState: Codable {
        var startedAt: Date
        var sourceFolder: String
        var destination: String
        var totalBytes: Int64
        var totalFiles: Int
        var completedBytes: Int64
        var completedFiles: Int
        var currentFile: String
        var lastUpdated: Date
    }

    private static var documents: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }
    private static var marker: URL { documents.appendingPathComponent(markerName) }
    static var logURL: URL { documents.appendingPathComponent(logName) }
    static var hasCrashLog: Bool { FileManager.default.fileExists(atPath: logURL.path) }

    static func beginSession() {
        guard FileManager.default.fileExists(atPath: marker.path),
              let data = try? Data(contentsOf: marker),
              let state = try? JSONDecoder().decode(ExportState.self, from: data) else { return }

        let diagnosticURL = documents.appendingPathComponent("Diagnostics", isDirectory: true)
            .appendingPathComponent("GameExport-log.txt")
        let priorExportLog = (try? String(contentsOf: diagnosticURL, encoding: .utf8)) ?? "No export log was persisted."
        let report = [
            "STEAMVAULT INTERRUPTED EXPORT REPORT",
            "Detected: \\(ISO8601DateFormatter().string(from: Date()))",
            "Started: \\(ISO8601DateFormatter().string(from: state.startedAt))",
            "Source folder: \\(state.sourceFolder)",
            "Destination: \\(state.destination)",
            "Progress at last checkpoint: \\(state.completedFiles)/\\(state.totalFiles) files",
            "Bytes at last checkpoint: \\(state.completedBytes) / \\(state.totalBytes)",
            "Last file: \\(state.currentFile.isEmpty ? "Not recorded" : state.currentFile)",
            "Last checkpoint: \\(ISO8601DateFormatter().string(from: state.lastUpdated))",
            "",
            "Termination reason: Unknown. iOS does not provide an app-readable guarantee that distinguishes memory pressure, system termination, force quit, or a crash.",
            "",
            "PREVIOUS GAME EXPORT LOG",
            priorExportLog
        ].joined(separator: "\\n")
        try? report.write(to: logURL, atomically: true, encoding: .utf8)
        try? FileManager.default.removeItem(at: marker)
    }

    static func beginExport(folder: URL, destination: URL, totalBytes: Int64, totalFiles: Int) {
        let now = Date()
        let state = ExportState(startedAt: now, sourceFolder: folder.lastPathComponent,
            destination: destination.lastPathComponent, totalBytes: totalBytes, totalFiles: totalFiles,
            completedBytes: 0, completedFiles: 0, currentFile: "", lastUpdated: now)
        persist(state)
    }

    static func updateExport(currentFile: String, completedBytes: Int64, completedFiles: Int) {
        guard let data = try? Data(contentsOf: marker),
              var state = try? JSONDecoder().decode(ExportState.self, from: data) else { return }
        state.currentFile = currentFile
        state.completedBytes = completedBytes
        state.completedFiles = completedFiles
        state.lastUpdated = Date()
        persist(state)
    }

    static func finishExport() {
        try? FileManager.default.removeItem(at: marker)
    }

    private static func persist(_ state: ExportState) {
        guard let data = try? JSONEncoder().encode(state) else { return }
        try? data.write(to: marker, options: .atomic)
    }
}
