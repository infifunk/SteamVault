import Foundation

struct SteamVaultZipProgress: Sendable {
    let phase: String
    let completed: Int64
    let total: Int64
    var fraction: Double { total > 0 ? min(1, Double(completed) / Double(total)) : 0 }
}

enum SteamVaultZipError: LocalizedError {
    case archiveTooLarge
    case unreadableFile(String)
    case verificationFailed(String)

    var errorDescription: String? {
        switch self {
        case .archiveTooLarge: return "The selected folder exceeds the supported ZIP64 limits."
        case .unreadableFile(let name): return "Couldn't read \(name) while creating the ZIP."
        case .verificationFailed(let name): return "ZIP verification failed for \(name). The archive will not be exported."
        }
    }
}

/// Creates an uncompressed ZIP64 archive, then verifies every archived byte
/// against its source file before the caller is allowed to export it.
enum SteamVaultZip {
    private static let chunkSize = 1_048_576

    private struct Entry {
        let name: Data
        let source: URL?
        let crc: UInt32
        let size: UInt64
        let localOffset: UInt64
        let dataOffset: UInt64
        let isDirectory: Bool
    }

    static func create(from folder: URL, to destination: URL,
                        progress: @Sendable (SteamVaultZipProgress) -> Void = { _ in }) throws {
        let fm = FileManager.default
        let root = folder.standardizedFileURL
        SteamLog.event(code: "ZIP-001", message: "Game export ZIP scan started")
        guard let enumerator = fm.enumerator(at: root,
            includingPropertiesForKeys: [.isDirectoryKey, .fileSizeKey],
            options: [.skipsHiddenFiles]) else {
            throw SteamVaultZipError.unreadableFile(root.lastPathComponent)
        }

        var totalBytes: Int64 = 0
        progress(SteamVaultZipProgress(phase: "Scanning files", completed: 0, total: 1))
        while let url = enumerator.nextObject() as? URL {
            let values = try url.resourceValues(forKeys: [.isDirectoryKey, .fileSizeKey])
            if values.isDirectory != true { totalBytes += Int64(values.fileSize ?? 0) }
        }
        SteamLog.event(code: "ZIP-002", message: "Game export file scan completed", details: "total_bytes=\(totalBytes)")
        progress(SteamVaultZipProgress(phase: "Preparing archive", completed: 0, total: max(totalBytes, 1)))
        guard let writerEnumerator = fm.enumerator(at: root,
            includingPropertiesForKeys: [.isDirectoryKey, .fileSizeKey],
            options: [.skipsHiddenFiles]) else {
            throw SteamVaultZipError.unreadableFile(root.lastPathComponent)
        }
        try? fm.removeItem(at: destination)
        guard fm.createFile(atPath: destination.path, contents: Data()) else {
            throw SteamVaultZipError.unreadableFile(destination.lastPathComponent)
        }

        do {
            let output = try FileHandle(forWritingTo: destination)
            defer { try? output.close() }
            var entries: [Entry] = []
            var offset: UInt64 = 0
            SteamLog.event(code: "ZIP-003", message: "Game export ZIP creation started", details: "total_bytes=\(totalBytes)")

            var processedBytes: Int64 = 0
            while let url = writerEnumerator.nextObject() as? URL {
                let values = try url.resourceValues(forKeys: [.isDirectoryKey, .fileSizeKey])
                let isDirectory = values.isDirectory == true
                let relative = String(url.standardizedFileURL.path.dropFirst(root.path.count))
                    .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
                let entryPath = root.lastPathComponent + "/" + relative + (isDirectory ? "/" : "")
                guard let name = entryPath.data(using: .utf8), name.count <= Int(UInt16.max) else {
                    throw SteamVaultZipError.unreadableFile(url.lastPathComponent)
                }

                let size: UInt64
                let crc: UInt32
                if isDirectory {
                    size = 0
                    crc = 0
                } else {
                    (size, crc) = try measure(url)
                }

                let localOffset = offset
                var extra = Data()
                extra.u16(0x0001); extra.u16(16)
                extra.u64(size); extra.u64(size)

                var header = Data()
                header.u32(0x04034b50)
                header.u16(45)
                header.u16(0x0800)
                header.u16(0)
                header.u16(0); header.u16(0)
                header.u32(crc)
                header.u32(UInt32.max); header.u32(UInt32.max)
                header.u16(UInt16(name.count)); header.u16(UInt16(extra.count))
                header.append(name); header.append(extra)
                try output.write(contentsOf: header)
                offset += UInt64(header.count)
                let dataOffset = offset

                if !isDirectory {
                    try copyFile(url, to: output)
                    offset += size
                    processedBytes += Int64(size)
                    progress(SteamVaultZipProgress(phase: "Creating ZIP", completed: processedBytes,
                                                   total: max(totalBytes, 1)))
                }

                entries.append(Entry(name: name, source: isDirectory ? nil : url,
                    crc: crc, size: size, localOffset: localOffset,
                    dataOffset: dataOffset, isDirectory: isDirectory))
            }

            let centralOffset = offset
            for entry in entries {
                var extra = Data()
                extra.u16(0x0001); extra.u16(24)
                extra.u64(entry.size); extra.u64(entry.size); extra.u64(entry.localOffset)

                var record = Data()
                record.u32(0x02014b50)
                record.u16(45); record.u16(45)
                record.u16(0x0800); record.u16(0)
                record.u16(0); record.u16(0)
                record.u32(entry.crc)
                record.u32(UInt32.max); record.u32(UInt32.max)
                record.u16(UInt16(entry.name.count)); record.u16(UInt16(extra.count))
                record.u16(0); record.u16(0); record.u16(0)
                record.u32(entry.isDirectory ? 0x10 : 0)
                record.u32(UInt32.max)
                record.append(entry.name); record.append(extra)
                try output.write(contentsOf: record)
                offset += UInt64(record.count)
            }

            let centralSize = offset - centralOffset
            let zip64EndOffset = offset
            var zip64End = Data()
            zip64End.u32(0x06064b50)
            zip64End.u64(44)
            zip64End.u16(45); zip64End.u16(45)
            zip64End.u32(0); zip64End.u32(0)
            zip64End.u64(UInt64(entries.count)); zip64End.u64(UInt64(entries.count))
            zip64End.u64(centralSize); zip64End.u64(centralOffset)
            try output.write(contentsOf: zip64End)

            var locator = Data()
            locator.u32(0x07064b50); locator.u32(0)
            locator.u64(zip64EndOffset); locator.u32(1)
            try output.write(contentsOf: locator)

            var end = Data()
            end.u32(0x06054b50); end.u16(0); end.u16(0)
            end.u16(UInt16.max); end.u16(UInt16.max)
            end.u32(UInt32.max); end.u32(UInt32.max); end.u16(0)
            try output.write(contentsOf: end)
            try output.synchronize()
            try output.close()

            SteamLog.event(code: "ZIP-004", message: "Game export ZIP file created", details: "entries=\(entries.count), archive_bytes=\(offset)")
            SteamLog.event(code: "ZIP-005", message: "Game export ZIP verification started")
            progress(SteamVaultZipProgress(phase: "Verifying ZIP", completed: 0, total: max(totalBytes, 1)))
            try verify(entries: entries, archive: destination,
                       centralOffset: centralOffset, centralSize: centralSize,
                       zip64EndOffset: zip64EndOffset, totalBytes: totalBytes, progress: progress)
            SteamLog.event(code: "ZIP-006", message: "Game export ZIP verification completed", details: "entries=\(entries.count), source_bytes=\(totalBytes)")
            progress(SteamVaultZipProgress(phase: "Verified", completed: max(totalBytes, 1),
                                           total: max(totalBytes, 1)))
        } catch {
            SteamLog.event(code: "ZIP-099", severity: .error, message: "Game export ZIP creation or verification failed", details: error.localizedDescription)
            try? fm.removeItem(at: destination)
            throw error
        }
    }

    private static func measure(_ url: URL) throws -> (UInt64, UInt32) {
        let input: FileHandle
        do { input = try FileHandle(forReadingFrom: url) }
        catch { throw SteamVaultZipError.unreadableFile(url.lastPathComponent) }
        defer { try? input.close() }
        var total: UInt64 = 0
        var crc: UInt32 = 0xFFFFFFFF
        while true {
            let data = try input.read(upToCount: chunkSize) ?? Data()
            if data.isEmpty { break }
            total += UInt64(data.count)
            crc = updateCRC(crc, with: data)
        }
        return (total, crc ^ 0xFFFFFFFF)
    }

    private static func copyFile(_ url: URL, to output: FileHandle) throws {
        let input: FileHandle
        do { input = try FileHandle(forReadingFrom: url) }
        catch { throw SteamVaultZipError.unreadableFile(url.lastPathComponent) }
        defer { try? input.close() }
        while true {
            let data = try input.read(upToCount: chunkSize) ?? Data()
            if data.isEmpty { break }
            try output.write(contentsOf: data)
        }
    }

    private static func verify(entries: [Entry], archive: URL,
        centralOffset: UInt64, centralSize: UInt64, zip64EndOffset: UInt64,
        totalBytes: Int64, progress: @Sendable (SteamVaultZipProgress) -> Void) throws {
        let archiveHandle = try FileHandle(forReadingFrom: archive)
        defer { try? archiveHandle.close() }

        try archiveHandle.seek(toOffset: centralOffset)
        var verifiedBytes: Int64 = 0
        for entry in entries {
            let fixed = try readExact(archiveHandle, count: 46)
            guard fixed.u32(at: 0) == 0x02014b50,
                  fixed.u32(at: 16) == entry.crc,
                  fixed.u32(at: 20) == UInt32.max,
                  fixed.u32(at: 24) == UInt32.max,
                  fixed.u32(at: 42) == UInt32.max else {
                throw SteamVaultZipError.verificationFailed(String(data: entry.name, encoding: .utf8) ?? "central directory")
            }
            let nameLength = Int(fixed.u16(at: 28))
            let extraLength = Int(fixed.u16(at: 30))
            let commentLength = Int(fixed.u16(at: 32))
            let name = try readExact(archiveHandle, count: nameLength)
            let extra = try readExact(archiveHandle, count: extraLength)
            _ = try readExact(archiveHandle, count: commentLength)
            guard name == entry.name,
                  extra.u16(at: 0) == 0x0001,
                  extra.u16(at: 2) == 24,
                  extra.u64(at: 4) == entry.size,
                  extra.u64(at: 12) == entry.size,
                  extra.u64(at: 20) == entry.localOffset else {
                throw SteamVaultZipError.verificationFailed(String(data: entry.name, encoding: .utf8) ?? "central directory")
            }

            let saved = try archiveHandle.offset()
            try archiveHandle.seek(toOffset: entry.localOffset)
            let local = try readExact(archiveHandle, count: 30)
            let localNameLength = Int(local.u16(at: 26))
            let localExtraLength = Int(local.u16(at: 28))
            let localName = try readExact(archiveHandle, count: localNameLength)
            let localExtra = try readExact(archiveHandle, count: localExtraLength)
            guard local.u32(at: 0) == 0x04034b50,
                  local.u16(at: 8) == 0,
                  local.u32(at: 14) == entry.crc,
                  localName == entry.name,
                  localExtra.u16(at: 0) == 0x0001,
                  localExtra.u64(at: 4) == entry.size,
                  localExtra.u64(at: 12) == entry.size else {
                throw SteamVaultZipError.verificationFailed(String(data: entry.name, encoding: .utf8) ?? "local header")
            }
            try archiveHandle.seek(toOffset: saved)

            let centralCursor = try archiveHandle.offset()
            if let source = entry.source {
                try verifyBytes(source: source, archive: archiveHandle,
                                archiveOffset: entry.dataOffset, size: entry.size,
                                name: String(data: entry.name, encoding: .utf8) ?? source.lastPathComponent)
                verifiedBytes += Int64(entry.size)
                progress(SteamVaultZipProgress(phase: "Verifying ZIP", completed: verifiedBytes,
                                               total: max(totalBytes, 1)))
            }
            try archiveHandle.seek(toOffset: centralCursor)
        }

        let expectedCentralEnd = centralOffset + centralSize
        guard try archiveHandle.offset() == expectedCentralEnd else {
            throw SteamVaultZipError.verificationFailed("central directory length")
        }
        try archiveHandle.seek(toOffset: zip64EndOffset)
        let zip64End = try readExact(archiveHandle, count: 56)
        guard zip64End.u32(at: 0) == 0x06064b50,
              zip64End.u64(at: 4) == 44,
              zip64End.u64(at: 24) == UInt64(entries.count),
              zip64End.u64(at: 32) == UInt64(entries.count),
              zip64End.u64(at: 40) == centralSize,
              zip64End.u64(at: 48) == centralOffset else {
            throw SteamVaultZipError.verificationFailed("ZIP64 end record")
        }
        let locator = try readExact(archiveHandle, count: 20)
        guard locator.u32(at: 0) == 0x07064b50,
              locator.u32(at: 4) == 0,
              locator.u64(at: 8) == zip64EndOffset,
              locator.u32(at: 16) == 1 else {
            throw SteamVaultZipError.verificationFailed("ZIP64 locator")
        }
        let end = try readExact(archiveHandle, count: 22)
        guard end.u32(at: 0) == 0x06054b50,
              end.u16(at: 8) == UInt16.max,
              end.u16(at: 10) == UInt16.max,
              end.u32(at: 12) == UInt32.max,
              end.u32(at: 16) == UInt32.max,
              end.u16(at: 20) == 0 else {
            throw SteamVaultZipError.verificationFailed("ZIP end record")
        }
        let archiveLength = try archiveHandle.offset()
        guard archiveLength == zip64EndOffset + 56 + 20 + 22 else {
            throw SteamVaultZipError.verificationFailed("archive length")
        }
    }

    private static func verifyBytes(source: URL, archive: FileHandle,
        archiveOffset: UInt64, size: UInt64, name: String) throws {
        let sourceHandle: FileHandle
        do { sourceHandle = try FileHandle(forReadingFrom: source) }
        catch { throw SteamVaultZipError.unreadableFile(source.lastPathComponent) }
        defer { try? sourceHandle.close() }
        try archive.seek(toOffset: archiveOffset)
        var remaining = size
        while remaining > 0 {
            let count = Int(min(UInt64(chunkSize), remaining))
            let original = try readExact(sourceHandle, count: count)
            let archived = try readExact(archive, count: count)
            guard original == archived else { throw SteamVaultZipError.verificationFailed(name) }
            remaining -= UInt64(count)
        }
        guard (try sourceHandle.read(upToCount: 1) ?? Data()).isEmpty else {
            throw SteamVaultZipError.verificationFailed(name)
        }
    }

    private static func readExact(_ handle: FileHandle, count: Int) throws -> Data {
        let data = try handle.read(upToCount: count) ?? Data()
        guard data.count == count else { throw SteamVaultZipError.verificationFailed("unexpected end of ZIP") }
        return data
    }

    private static func updateCRC(_ crc: UInt32, with data: Data) -> UInt32 {
        var value = crc
        for byte in data {
            value ^= UInt32(byte)
            for _ in 0..<8 { value = (value & 1) == 1 ? (value >> 1) ^ 0xEDB88320 : value >> 1 }
        }
        return value
    }
}

private extension Data {
    func u16(at offset: Int) -> UInt16 {
        UInt16(self[offset]) | (UInt16(self[offset + 1]) << 8)
    }
    func u32(at offset: Int) -> UInt32 {
        UInt32(self[offset]) | (UInt32(self[offset + 1]) << 8)
            | (UInt32(self[offset + 2]) << 16) | (UInt32(self[offset + 3]) << 24)
    }
    func u64(at offset: Int) -> UInt64 {
        UInt64(u32(at: offset)) | (UInt64(u32(at: offset + 4)) << 32)
    }
    mutating func u16(_ value: UInt16) {
        append(UInt8(value & 0xFF)); append(UInt8((value >> 8) & 0xFF))
    }
    mutating func u32(_ value: UInt32) {
        append(UInt8(value & 0xFF)); append(UInt8((value >> 8) & 0xFF))
        append(UInt8((value >> 16) & 0xFF)); append(UInt8((value >> 24) & 0xFF))
    }
    mutating func u64(_ value: UInt64) {
        u32(UInt32(value & 0xFFFFFFFF)); u32(UInt32(value >> 32))
    }
}
