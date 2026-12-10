import Foundation
import Darwin
import CommonCrypto

struct SteamArchiveVerificationReport: Sendable {
    let appID: UInt32
    let gameName: String
    let matched: Int
    let missing: Int
    let corrupted: Int
    let unexpected: Int
    let depotRecords: [String]
    let matchedFiles: [String]
    let missingFiles: [String]
    let corruptedFiles: [String]
    let unexpectedFiles: [String]
    var passed: Bool { missing == 0 && corrupted == 0 && unexpected == 0 && matched > 0 }
}

enum SteamArchiveValidationError: LocalizedError {
    case malformed(String)
    case unsupportedCompression(String)
    case unsafePath(String)
    var errorDescription: String? {
        switch self {
        case .malformed(let reason): return "Invalid ZIP archive: \(reason)"
        case .unsupportedCompression(let name): return "Unsupported ZIP compression in \(name). SteamVault Store-mode ZIPs are required."
        case .unsafePath(let name): return "The archive contains an unsafe path: \(name)"
        }
    }
}

struct SteamArchiveEntry: Sendable {
    let path: String
    let crc32: UInt32
    let compressedSize: UInt64
    let uncompressedSize: UInt64
    let method: UInt16
    let dataOffset: UInt64
}

enum SteamArchiveReader {
    private static func u16(_ d: Data, _ o: Int) -> UInt16 { UInt16(d[o]) | UInt16(d[o+1]) << 8 }
    private static func u32(_ d: Data, _ o: Int) -> UInt32 {
        UInt32(d[o]) | UInt32(d[o+1]) << 8 | UInt32(d[o+2]) << 16 | UInt32(d[o+3]) << 24
    }
    private static func u64(_ d: Data, _ o: Int) -> UInt64 { UInt64(u32(d,o)) | UInt64(u32(d,o+4)) << 32 }

    /// Reads only ZIP metadata. File payloads stay inside the selected archive.
    static func entries(in archive: URL) throws -> [SteamArchiveEntry] {
        let h = try FileHandle(forReadingFrom: archive)
        defer { try? h.close() }
        let length = try h.seekToEnd()
        guard length >= 22 else { throw SteamArchiveValidationError.malformed("end record is missing") }
        let tailCount = Int(min(length, 65_557))
        try h.seek(toOffset: length - UInt64(tailCount))
        let tail = try h.read(upToCount: tailCount) ?? Data()
        guard tail.count >= 22, let eocd = (0...(tail.count - 22)).reversed().first(where: {
            tail[$0] == 0x50 && tail[$0+1] == 0x4b && tail[$0+2] == 0x05 && tail[$0+3] == 0x06
        }) else { throw SteamArchiveValidationError.malformed("end record not found") }
        var count = UInt64(u16(tail,eocd+10))
        var cdSize = UInt64(u32(tail,eocd+12))
        var cdOffset = UInt64(u32(tail,eocd+16))
        if count == UInt64(UInt16.max) || cdSize == UInt64(UInt32.max) || cdOffset == UInt64(UInt32.max) {
            let absolute = length - UInt64(tailCount) + UInt64(eocd)
            guard absolute >= 20 else { throw SteamArchiveValidationError.malformed("ZIP64 locator missing") }
            try h.seek(toOffset: absolute - 20)
            let locator = try h.read(upToCount: 20) ?? Data()
            guard locator.count == 20, u32(locator,0) == 0x07064b50 else { throw SteamArchiveValidationError.malformed("ZIP64 locator invalid") }
            try h.seek(toOffset: u64(locator,8))
            let record = try h.read(upToCount: 56) ?? Data()
            guard record.count == 56, u32(record,0) == 0x06064b50 else { throw SteamArchiveValidationError.malformed("ZIP64 end record invalid") }
            count = u64(record,32); cdSize = u64(record,40); cdOffset = u64(record,48)
        }
        guard count <= 200_000, cdOffset <= length, cdSize <= length - cdOffset, cdSize <= 256 * 1024 * 1024 else {
            throw SteamArchiveValidationError.malformed("central directory exceeds safe limits")
        }
        try h.seek(toOffset: cdOffset)
        let cd = try h.read(upToCount: Int(cdSize)) ?? Data()
        guard cd.count == Int(cdSize) else { throw SteamArchiveValidationError.malformed("central directory truncated") }
        var result: [SteamArchiveEntry] = []
        var cursor = 0
        for _ in 0..<count {
            guard cursor + 46 <= cd.count, u32(cd,cursor) == 0x02014b50 else {
                throw SteamArchiveValidationError.malformed("central directory entry invalid")
            }
            let flags = u16(cd,cursor+8), method = u16(cd,cursor+10), crc = u32(cd,cursor+16)
            var compressed = UInt64(u32(cd,cursor+20)), uncompressed = UInt64(u32(cd,cursor+24))
            let nameLen = Int(u16(cd,cursor+28)), extraLen = Int(u16(cd,cursor+30)), commentLen = Int(u16(cd,cursor+32))
            var localOffset = UInt64(u32(cd,cursor+42))
            let end = cursor + 46 + nameLen + extraLen + commentLen
            guard end <= cd.count else { throw SteamArchiveValidationError.malformed("entry exceeds central directory") }
            let nameData = cd.subdata(in:(cursor+46)..<(cursor+46+nameLen))
            guard let name = String(data:nameData,encoding:.utf8) ?? String(data:nameData,encoding:.isoLatin1) else {
                throw SteamArchiveValidationError.malformed("filename encoding invalid")
            }
            let extraStart = cursor + 46 + nameLen
            if compressed == UInt64(UInt32.max) || uncompressed == UInt64(UInt32.max) || localOffset == UInt64(UInt32.max) {
                var x = extraStart
                while x + 4 <= extraStart + extraLen {
                    let tag = u16(cd,x), n = Int(u16(cd,x+2)); x += 4
                    guard x+n <= extraStart+extraLen else { break }
                    if tag == 1 {
                        var p=x
                        if uncompressed == UInt64(UInt32.max), p+8 <= x+n { uncompressed=u64(cd,p); p += 8 }
                        if compressed == UInt64(UInt32.max), p+8 <= x+n { compressed=u64(cd,p); p += 8 }
                        if localOffset == UInt64(UInt32.max), p+8 <= x+n { localOffset=u64(cd,p) }
                        break
                    }
                    x += n
                }
            }
            guard flags & 1 == 0 else { throw SteamArchiveValidationError.malformed("encrypted entries are not supported") }
            guard !name.hasPrefix("/"), !name.contains(":"), !name.split(separator:"/").contains("..") else {
                throw SteamArchiveValidationError.unsafePath(name)
            }
            if !name.hasSuffix("/") {
                guard method == 0 else { throw SteamArchiveValidationError.unsupportedCompression(name) }
                guard compressed == uncompressed, localOffset <= length, length - localOffset >= 30 else {
                    throw SteamArchiveValidationError.malformed("stored entry size or offset invalid: \(name)")
                }
                try h.seek(toOffset: localOffset)
                let local = try h.read(upToCount: 30) ?? Data()
                guard local.count == 30, u32(local,0) == 0x04034b50 else {
                    throw SteamArchiveValidationError.malformed("local header invalid: \(name)")
                }
                let dataOffset = localOffset + 30 + UInt64(u16(local,26)) + UInt64(u16(local,28))
                guard dataOffset <= length, compressed <= length - dataOffset else {
                    throw SteamArchiveValidationError.malformed("entry data outside archive: \(name)")
                }
                result.append(SteamArchiveEntry(path:name, crc32:crc, compressedSize:compressed,
                                                uncompressedSize:uncompressed, method:method, dataOffset:dataOffset))
            }
            cursor = end
        }
        return result
    }

    /// Verifies a ZIP entry in place using bounded reads; never writes game data to disk.
    static func verify(_ entry: SteamArchiveEntry, archive: URL, chunks: [DepotManifest.ChunkEntry]) throws -> [Bool] {
        let fd = open(archive.path, O_RDONLY)
        guard fd >= 0 else { throw SteamArchiveValidationError.malformed("archive could not be opened") }
        defer { close(fd) }
        var results = [Bool](repeating:false, count:chunks.count)
        var digest = [UInt8](repeating:0, count:Int(CC_SHA1_DIGEST_LENGTH))
        for (i, chunk) in chunks.enumerated() {
            if i % 16 == 0 { try Task.checkCancellation() }
            let n = Int(chunk.uncompressedSize)
            guard chunk.sha.count == Int(CC_SHA1_DIGEST_LENGTH), n > 0, n <= 16 << 20,
                  chunk.offset <= entry.uncompressedSize,
                  UInt64(n) <= entry.uncompressedSize - chunk.offset else { continue }
            var bytes = [UInt8](repeating:0, count:n)
            let readCount = bytes.withUnsafeMutableBytes { pread(fd, $0.baseAddress, n, off_t(entry.dataOffset + chunk.offset)) }
            guard readCount == n else { continue }
            bytes.withUnsafeBytes { _ = CC_SHA1($0.baseAddress, CC_LONG(n), &digest) }
            results[i] = Data(digest) == chunk.sha
        }
        // Independently validate ZIP CRC in a streaming pass.
        var crc: UInt32 = 0
        var offset: UInt64 = 0
        while offset < entry.compressedSize {
            try Task.checkCancellation()
            let n = Int(min(1_048_576, entry.compressedSize - offset))
            var bytes = [UInt8](repeating:0, count:n)
            let readCount = bytes.withUnsafeMutableBytes { pread(fd, $0.baseAddress, n, off_t(entry.dataOffset + offset)) }
            guard readCount == n else { throw SteamArchiveValidationError.malformed("truncated ZIP entry: \(entry.path)") }
            crc = bytes.withUnsafeBytes { UInt32(truncatingIfNeeded: crc32(uLong(crc), $0.bindMemory(to:Bytef.self).baseAddress, uInt(n))) }
            offset += UInt64(n)
        }
        guard crc == entry.crc32 else { return [Bool](repeating:false, count:chunks.count) }
        return results
    }
}
