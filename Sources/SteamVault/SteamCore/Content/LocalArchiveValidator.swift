import Foundation
import CryptoKit

struct LocalArchiveVerificationReport: Sendable {
    let appID: UInt32
    let gameName: String
    let matched: Int
    let missing: Int
    let corrupted: Int
    let unexpected: Int
    let matchedFiles: [String]
    let missingFiles: [String]
    let corruptedFiles: [String]
    let unexpectedFiles: [String]
    var passed: Bool { missing == 0 && corrupted == 0 && unexpected == 0 && matched > 0 }
}

/// Compares a SteamVault ZIP with the exact installed package in Downloads.
/// The archive is read in place; no extraction or repair is performed.
enum LocalArchiveValidator {
    private static func normalized(_ path: String) -> String {
        path.replacingOccurrences(of: "\\", with: "/")
            .split(separator: "/", omittingEmptySubsequences: true)
            .map { $0.lowercased() }
            .joined(separator: "/")
    }

    private static func sha256(file url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while true {
            try Task.checkCancellation()
            let data = try handle.read(upToCount: 1_048_576) ?? Data()
            if data.isEmpty { break }
            hasher.update(data: data)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private static func sha256(entry: SteamArchiveEntry, handle: FileHandle) throws -> String {
        try handle.seek(toOffset: entry.dataOffset)
        var remaining = entry.uncompressedSize
        var hasher = SHA256()
        while remaining > 0 {
            try Task.checkCancellation()
            let count = Int(min(UInt64(1_048_576), remaining))
            let data = try handle.read(upToCount: count) ?? Data()
            guard data.count == count else {
                throw SteamArchiveValidationError.malformed("truncated ZIP entry: \(entry.path)")
            }
            hasher.update(data: data)
            remaining -= UInt64(count)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    static func verify(archive: URL, entries: [SteamArchiveEntry], installedRoot: URL,
                       appID: UInt32, gameName: String) throws -> LocalArchiveVerificationReport {
        let rootName = installedRoot.lastPathComponent
        var archiveFiles: [String: SteamArchiveEntry] = [:]
        for entry in entries {
            var path = entry.path.replacingOccurrences(of: "\\", with: "/")
            let first = path.split(separator: "/", omittingEmptySubsequences: true).first.map(String.init) ?? ""
            if first.caseInsensitiveCompare(rootName) == .orderedSame {
                path = String(path.dropFirst(first.count)).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            }
            let key = normalized(path)
            guard !key.isEmpty else { continue }
            if archiveFiles[key] != nil {
                throw SteamArchiveValidationError.malformed("duplicate ZIP path: \(entry.path)")
            }
            archiveFiles[key] = entry
        }

        let fm = FileManager.default
        guard let enumerator = fm.enumerator(at: installedRoot,
            includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey],
            options: [.skipsHiddenFiles]) else {
            throw SteamArchiveValidationError.malformed("installed game files could not be read")
        }
        var installedFiles: [String: URL] = [:]
        while let url = enumerator.nextObject() as? URL {
            try Task.checkCancellation()
            let values = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
            guard values.isRegularFile == true, values.isSymbolicLink != true else { continue }
            let relative = String(url.standardizedFileURL.path.dropFirst(installedRoot.standardizedFileURL.path.count))
                .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            let key = normalized(relative)
            if !key.isEmpty { installedFiles[key] = url }
        }
        guard !installedFiles.isEmpty else {
            throw SteamArchiveValidationError.malformed("the installed game folder contains no readable files")
        }

        var matched = 0, missing = 0, corrupted = 0
        var matchedNames: [String] = [], missingNames: [String] = [], corruptedNames: [String] = []
        let orderedFiles = installedFiles.sorted(by: { $0.key < $1.key })
        let archiveHandle = try FileHandle(forReadingFrom: archive)
        defer { try? archiveHandle.close() }

        for (index, pair) in orderedFiles.enumerated() {
            try Task.checkCancellation()
            let (key, localURL) = pair
            let display = String(localURL.path.dropFirst(installedRoot.path.count)).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            SVCrashLog.updateValidation(stage: "Comparing installed files",
                currentFile: display, completedFiles: index, totalFiles: orderedFiles.count)
            guard let entry = archiveFiles[key] else {
                missing += 1; missingNames.append(display); continue
            }
            let localSize = try localURL.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? -1
            guard localSize >= 0, UInt64(localSize) == entry.uncompressedSize else {
                corrupted += 1; corruptedNames.append(display + " (size mismatch)"); continue
            }
            let localHash = try sha256(file: localURL)
            let archiveHash = try sha256(entry: entry, handle: archiveHandle)
            if localHash == archiveHash {
                matched += 1; matchedNames.append(display)
            } else {
                corrupted += 1; corruptedNames.append(display)
            }
        }
        SVCrashLog.updateValidation(stage: "Comparing installed files",
            currentFile: "", completedFiles: orderedFiles.count, totalFiles: orderedFiles.count)
        let unexpected = archiveFiles.keys.filter { installedFiles[$0] == nil }.sorted()
        return LocalArchiveVerificationReport(appID: appID, gameName: gameName,
            matched: matched, missing: missing, corrupted: corrupted, unexpected: unexpected.count,
            matchedFiles: matchedNames, missingFiles: missingNames,
            corruptedFiles: corruptedNames, unexpectedFiles: unexpected)
    }
}
