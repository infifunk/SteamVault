import Foundation

enum SteamVaultZipError: LocalizedError {
    case fileTooLarge(String)
    case archiveTooLarge
    case unreadableFile(String)

    var errorDescription: String? {
        switch self {
        case .fileTooLarge(let name): return "\(name) is too large for a standard ZIP archive."
        case .archiveTooLarge: return "The ZIP archive exceeds the supported size."
        case .unreadableFile(let name): return "Couldn't read \(name) while creating the ZIP."
        }
    }
}

/// Writes a standards-compliant ZIP32 archive using the uncompressed STORE method.
/// File contents are streamed in bounded chunks so large game folders aren't loaded into RAM.
enum SteamVaultZip {
    private struct Entry {
        let name: Data
        let crc: UInt32
        let size: UInt32
        let offset: UInt32
        let isDirectory: Bool
    }

    static func create(from folder: URL, to destination: URL) throws {
        let fm = FileManager.default
        let rootName = folder.lastPathComponent
        guard let enumerator = fm.enumerator(at: folder, includingPropertiesForKeys: [.isDirectoryKey, .fileSizeKey], options: [.skipsHiddenFiles]) else {
            throw SteamVaultZipError.unreadableFile(rootName)
        }
        let urls = (enumerator.allObjects as? [URL] ?? []).sorted { $0.path < $1.path }
        let output = try FileHandle(forWritingTo: createEmptyFile(at: destination))
        defer { try? output.close() }

        var entries: [Entry] = []
        var offset: UInt64 = 0
        for url in urls {
            let values = try url.resourceValues(forKeys: [.isDirectoryKey, .fileSizeKey])
            let isDirectory = values.isDirectory == true
            let relative = String(url.path.dropFirst(folder.path.count)).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            let path = rootName + "/" + relative + (isDirectory ? "/" : "")
            guard let name = path.data(using: .utf8), name.count <= Int(UInt16.max) else {
                throw SteamVaultZipError.unreadableFile(url.lastPathComponent)
            }
            let size64 = UInt64(values.fileSize ?? 0)
            guard size64 <= UInt64(UInt32.max) else { throw SteamVaultZipError.fileTooLarge(url.lastPathComponent) }
            guard offset <= UInt64(UInt32.max) else { throw SteamVaultZipError.archiveTooLarge }

            let crc = isDirectory ? UInt32(0) : try checksum(of: url)
            let size = UInt32(size64)
            let localOffset = UInt32(offset)
            var header = Data()
            header.u32(0x04034b50); header.u16(20); header.u16(0x0800); header.u16(0)
            header.u16(0); header.u16(0); header.u32(crc); header.u32(size); header.u32(size)
            header.u16(UInt16(name.count)); header.u16(0); header.append(name)
            try output.write(contentsOf: header)
            offset += UInt64(header.count)

            if !isDirectory {
                let input: FileHandle
                do { input = try FileHandle(forReadingFrom: url) }
                catch { throw SteamVaultZipError.unreadableFile(url.lastPathComponent) }
                do {
                    while true {
                        let chunk = try input.read(upToCount: 1_048_576) ?? Data()
                        if chunk.isEmpty { break }
                        try output.write(contentsOf: chunk)
                        offset += UInt64(chunk.count)
                        guard offset <= UInt64(UInt32.max) else { throw SteamVaultZipError.archiveTooLarge }
                    }
                    try input.close()
                } catch {
                    try? input.close()
                    throw error
                }
            }
            entries.append(Entry(name: name, crc: crc, size: size, offset: localOffset, isDirectory: isDirectory))
        }

        let centralOffset = offset
        var central = Data()
        for entry in entries {
            central.u32(0x02014b50); central.u16(20); central.u16(20); central.u16(0x0800); central.u16(0)
            central.u16(0); central.u16(0); central.u32(entry.crc); central.u32(entry.size); central.u32(entry.size)
            central.u16(UInt16(entry.name.count)); central.u16(0); central.u16(0); central.u16(0); central.u16(0)
            central.u32(entry.isDirectory ? 0x10 : 0); central.u32(entry.offset); central.append(entry.name)
        }
        guard entries.count <= Int(UInt16.max), centralOffset + UInt64(central.count) <= UInt64(UInt32.max) else {
            throw SteamVaultZipError.archiveTooLarge
        }
        try output.write(contentsOf: central)
        var end = Data()
        end.u32(0x06054b50); end.u16(0); end.u16(0)
        end.u16(UInt16(entries.count)); end.u16(UInt16(entries.count))
        end.u32(UInt32(central.count)); end.u32(UInt32(centralOffset)); end.u16(0)
        try output.write(contentsOf: end)
        try output.synchronize()
    }

    private static func createEmptyFile(at url: URL) throws -> URL {
        try? FileManager.default.removeItem(at: url)
        guard FileManager.default.createFile(atPath: url.path, contents: Data()) else {
            throw SteamVaultZipError.unreadableFile(url.lastPathComponent)
        }
        return url
    }

    private static func checksum(of url: URL) throws -> UInt32 {
        let handle: FileHandle
        do { handle = try FileHandle(forReadingFrom: url) }
        catch { throw SteamVaultZipError.unreadableFile(url.lastPathComponent) }
        defer { try? handle.close() }
        var crc: UInt32 = 0xFFFFFFFF
        while true {
            let chunk = try handle.read(upToCount: 1_048_576) ?? Data()
            if chunk.isEmpty { break }
            for byte in chunk {
                crc ^= UInt32(byte)
                for _ in 0..<8 { crc = (crc & 1) == 1 ? (crc >> 1) ^ 0xEDB88320 : crc >> 1 }
            }
        }
        return crc ^ 0xFFFFFFFF
    }
}

private extension Data {
    mutating func u16(_ value: UInt16) {
        append(UInt8(value & 0xFF)); append(UInt8((value >> 8) & 0xFF))
    }
    mutating func u32(_ value: UInt32) {
        append(UInt8(value & 0xFF)); append(UInt8((value >> 8) & 0xFF))
        append(UInt8((value >> 16) & 0xFF)); append(UInt8((value >> 24) & 0xFF))
    }
}
