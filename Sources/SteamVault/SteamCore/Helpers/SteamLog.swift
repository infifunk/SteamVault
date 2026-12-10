import Foundation
import OSLog

enum SteamLog {
    enum Severity: String { case debug = "DEBUG", info = "INFO", warning = "WARN", error = "ERROR" }
    private static let enabledKey = "steamvault.diagnostics.enabled"
    private static let logger = Logger(subsystem: "com.infifunk.steamvault", category: "diagnostics")
    private static let queue = DispatchQueue(label: "com.infifunk.steamvault.diagnostics")
    static var isEnabled: Bool { UserDefaults.standard.bool(forKey: enabledKey) }
    static let tracing = false
    private static var directory: URL? { FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?.appendingPathComponent("Diagnostics", isDirectory: true) }
    private static var currentFile: URL? { directory?.appendingPathComponent("SteamVault.log") }

    static func setEnabled(_ enabled: Bool) {
        UserDefaults.standard.set(enabled, forKey: enabledKey)
        if enabled { event(code: "SYS-001", message: "Diagnostic logging enabled") }
    }
    static func trace(_ message: @autoclosure () -> String) {
        guard isEnabled && tracing else { return }
        event(code: "DBG-001", severity: .debug, message: message())
    }
    static func event(_ message: String) {
        guard isEnabled else { return }
        event(code: "SYS-000", message: message)
    }
    static func event(code: String, severity: Severity = .info, message: String, details: String? = nil) {
        guard isEnabled else { return }
        let stamp = ISO8601DateFormatter().string(from: Date())
        let detail = details.map { " | details=\($0.replacingOccurrences(of: "\n", with: " "))" } ?? ""
        let line = "\(stamp) [\(severity.rawValue)] [\(code)] \(message)\(detail)"
        queue.async {
            guard let directory, let file = currentFile else { return }
            do {
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                if !FileManager.default.fileExists(atPath: file.path) { FileManager.default.createFile(atPath: file.path, contents: nil) }
                if let handle = try? FileHandle(forWritingTo: file) {
                    try handle.seekToEnd()
                    try handle.write(contentsOf: Data((line + "\n").utf8))
                    try handle.close()
                }
                let attrs = try? FileManager.default.attributesOfItem(atPath: file.path)
                if let size = attrs?[.size] as? NSNumber, size.intValue > 1_000_000 {
                    let previous = directory.appendingPathComponent("SteamVault.previous.log")
                    try? FileManager.default.removeItem(at: previous)
                    try? FileManager.default.moveItem(at: file, to: previous)
                }
            } catch { logger.error("Could not persist diagnostics: \(error.localizedDescription, privacy: .public)") }
        }

        switch severity {
        case .debug:
            logger.debug("\(line, privacy: .private)")
        case .info:
            logger.info("\(line, privacy: .private)")
        case .warning:
            logger.warning("\(line, privacy: .private)")
        case .error:
            logger.error("\(line, privacy: .private)")
        }
    }
    static func readLogs() -> String {
        queue.sync { readLogsOnQueue() }
    }

    private static func readLogsOnQueue() -> String {
        guard let directory else { return "No diagnostic logs are available." }
        let names = ["SteamVault.previous.log", "SteamVault.log"]
        let text = names.compactMap { try? String(contentsOf: directory.appendingPathComponent($0), encoding: .utf8) }.joined(separator: "\n")
        return text.isEmpty ? "No diagnostic events recorded yet." : text
    }
    static func exportURL() -> URL? {
        guard isEnabled else { return nil }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("SteamVault-Diagnostics.txt")
        do { try readLogs().write(to: url, atomically: true, encoding: .utf8); return url } catch { return nil }
    }
    static func clear() { queue.sync { if let directory { try? FileManager.default.removeItem(at: directory) } } }
}