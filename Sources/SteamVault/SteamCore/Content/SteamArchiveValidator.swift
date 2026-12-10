import Foundation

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
    case extractionFailed(String)

    var errorDescription: String? {
        switch self {
        case .malformed(let reason): return "Invalid ZIP archive: \(reason)"
        case .unsupportedCompression(let name): return "The archive uses unsupported compression for \(name). Re-export it from SteamVault using Store compression."
        case .unsafePath(let name): return "The archive contains an unsafe path: \(name)"
        case .extractionFailed(let name): return "Could not extract \(name)."
        }
    }
}

struct SteamArchiveEntry: Sendable {
    let path: String
    let crc32: UInt32
    let compressedSize: UInt64
    let uncompressedSize: UInt64
    let method: UInt16
    let localOffset: UInt64
}

/// Bounded ZIP/ZIP64 reader for SteamVault's Store-mode ZIP exports.
/// It reads the central directory (not local-header guesses), validates
/// offsets and CRCs, and rejects traversal paths before writing anything.
enum SteamArchiveReader {
    private struct Entry {
        let path: String
        let crc: UInt32
        let compressed: UInt64
        let uncompressed: UInt64
        let method: UInt16
        let localOffset: UInt64
        let directory: Bool
    }

    static func extract(_ archive: URL, to destination: URL) throws -> [String] {
        let handle = try FileHandle(forReadingFrom: archive)
        defer { try? handle.close() }
        let length = try handle.seekToEnd()
        guard length >= 22 else { throw SteamArchiveValidationError.malformed("end record is missing") }
        let tailCount = Int(min(length, 65_557))
        try handle.seek(toOffset: length - UInt64(tailCount))
        let tail = try handle.read(upToCount: tailCount) ?? Data()
        guard let eocd = (0...(max(0, tail.count - 22))).reversed().first(where: {
            tail[$0] == 0x50 && tail[$0+1] == 0x4b && tail[$0+2] == 0x05 && tail[$0+3] == 0x06
        }) else { throw SteamArchiveValidationError.malformed("end-of-central-directory record not found") }
        func u16(_ d: Data, _ o: Int) -> UInt16 { UInt16(d[o]) | UInt16(d[o+1]) << 8 }
        func u32(_ d: Data, _ o: Int) -> UInt32 { UInt32(d[o]) | UInt32(d[o+1]) << 8 | UInt32(d[o+2]) << 16 | UInt32(d[o+3]) << 24 }
        func u64(_ d: Data, _ o: Int) -> UInt64 { UInt64(u32(d,o)) | UInt64(u32(d,o+4)) << 32 }
        var count = UInt64(u16(tail,eocd+10))
        var cdSize = UInt64(u32(tail,eocd+12))
        var cdOffset = UInt64(u32(tail,eocd+16))
        if count == UInt64(UInt16.max) || cdSize == UInt64(UInt32.max) || cdOffset == UInt64(UInt32.max) {
            let absoluteEOCD = length - UInt64(tailCount) + UInt64(eocd)
            guard absoluteEOCD >= 20 else { throw SteamArchiveValidationError.malformed("ZIP64 locator missing") }
            try handle.seek(toOffset: absoluteEOCD - 20)
            let locator = try handle.read(upToCount: 20) ?? Data()
            guard locator.count == 20, u32(locator,0) == 0x07064b50 else {
                throw SteamArchiveValidationError.malformed("ZIP64 locator missing")
            }
            let zip64Offset = u64(locator,8)
            try handle.seek(toOffset: zip64Offset)
            let record = try handle.read(upToCount: 56) ?? Data()
            guard record.count >= 56, u32(record,0) == 0x06064b50 else {
                throw SteamArchiveValidationError.malformed("ZIP64 end record invalid")
            }
            count = u64(record,32); cdSize = u64(record,40); cdOffset = u64(record,48)
        }
        guard count <= 200_000, cdOffset <= length, cdSize <= length - cdOffset,
              cdSize <= 256 * 1024 * 1024 else {
            throw SteamArchiveValidationError.malformed("central directory exceeds safe limits")
        }
        try handle.seek(toOffset: cdOffset)
        let central = try handle.read(upToCount: Int(cdSize)) ?? Data()
        guard central.count == Int(cdSize) else { throw SteamArchiveValidationError.malformed("central directory truncated") }
        var entries: [Entry] = []
        var cursor = 0
        for _ in 0..<count {
            guard cursor + 46 <= central.count, u32(central,cursor) == 0x02014b50 else {
                throw SteamArchiveValidationError.malformed("central directory entry invalid")
            }
            let flags = u16(central,cursor+8), method = u16(central,cursor+10)
            let crc = u32(central,cursor+16)
            var compressed = UInt64(u32(central,cursor+20))
            var uncompressed = UInt64(u32(central,cursor+24))
            let nameLen = Int(u16(central,cursor+28)), extraLen = Int(u16(central,cursor+30))
            let commentLen = Int(u16(central,cursor+32))
            var localOffset = UInt64(u32(central,cursor+42))
            let end = cursor + 46 + nameLen + extraLen + commentLen
            guard end <= central.count else { throw SteamArchiveValidationError.malformed("entry extends beyond central directory") }
            let nameData = central.subdata(in:(cursor+46)..<(cursor+46+nameLen))
            guard let name = String(data:nameData,encoding:.utf8) ?? String(data:nameData,encoding:.isoLatin1) else {
                throw SteamArchiveValidationError.malformed("filename encoding invalid")
            }
            let extraStart = cursor+46+nameLen
            if compressed == UInt64(UInt32.max) || uncompressed == UInt64(UInt32.max) || localOffset == UInt64(UInt32.max) {
                var x = extraStart
                while x + 4 <= extraStart + extraLen {
                    let tag = u16(central,x), n = Int(u16(central,x+2)); x += 4
                    guard x+n <= extraStart+extraLen else { break }
                    if tag == 0x0001 {
                        var p=x
                        if uncompressed == UInt64(UInt32.max), p+8 <= x+n { uncompressed=u64(central,p); p += 8 }
                        if compressed == UInt64(UInt32.max), p+8 <= x+n { compressed=u64(central,p); p += 8 }
                        if localOffset == UInt64(UInt32.max), p+8 <= x+n { localOffset=u64(central,p) }
                        break
                    }
                    x += n
                }
            }
            guard flags & 1 == 0 else { throw SteamArchiveValidationError.malformed("encrypted ZIP entries are not supported") }
            guard !name.hasPrefix("/"), !name.contains(":"), !name.split(separator:"/").contains("..") else {
                throw SteamArchiveValidationError.unsafePath(name)
            }
            guard compressed <= UInt64(Int.max), uncompressed <= UInt64(Int.max),
                  localOffset < length else { throw SteamArchiveValidationError.malformed("entry size or offset is invalid") }
            entries.append(Entry(path:name,crc:crc,compressed:compressed,uncompressed:uncompressed,
                                 method:method,localOffset:localOffset,directory:name.hasSuffix("/")))
            cursor=end
        }
        try FileManager.default.createDirectory(at:destination,withIntermediateDirectories:true)
        var extracted:[String]=[]
        for entry in entries where !entry.directory {
            guard entry.method == 0 else { throw SteamArchiveValidationError.unsupportedCompression(entry.path) }
            guard entry.compressed == entry.uncompressed else {
                throw SteamArchiveValidationError.malformed("stored entry size mismatch: \(entry.path)")
            }
            try handle.seek(toOffset:entry.localOffset)
            let header=try handle.read(upToCount:30) ?? Data()
            guard header.count==30, u32(header,0)==0x04034b50 else {
                throw SteamArchiveValidationError.malformed("local header invalid: \(entry.path)")
            }
            let nameLen=Int(u16(header,26)), extraLen=Int(u16(header,28))
            let dataOffset=entry.localOffset+30+UInt64(nameLen+extraLen)
            guard dataOffset<=length, entry.compressed<=length-dataOffset else {
                throw SteamArchiveValidationError.malformed("entry data outside archive: \(entry.path)")
            }
            try handle.seek(toOffset:dataOffset)
            let outputURL=destination.appendingPathComponent(entry.path)
            let root=destination.standardizedFileURL.path+"/"
            let standardized=outputURL.standardizedFileURL
            guard standardized.path.hasPrefix(root) else { throw SteamArchiveValidationError.unsafePath(entry.path) }
            try FileManager.default.createDirectory(at:standardized.deletingLastPathComponent(),withIntermediateDirectories:true)
            guard FileManager.default.createFile(atPath:standardized.path,contents:nil) else {
                throw SteamArchiveValidationError.extractionFailed(entry.path)
            }
            let out=try FileHandle(forWritingTo:standardized)
            defer { try? out.close() }
            var remaining=entry.compressed
            var crc:UInt32=0
            while remaining>0 {
                let part=Int(min(remaining,1_048_576))
                guard let data=try handle.read(upToCount:part),data.count==part else {
                    throw SteamArchiveValidationError.malformed("truncated entry: \(entry.path)")
                }
                try out.write(contentsOf:data)
                crc = data.withUnsafeBytes { raw in
                    UInt32(truncatingIfNeeded: crc32(uLong(crc), raw.bindMemory(to:Bytef.self).baseAddress, uInt(data.count)))
                }
                remaining-=UInt64(part)
            }
            guard crc==entry.crc else { throw SteamArchiveValidationError.malformed("ZIP CRC mismatch: \(entry.path)") }
            extracted.append(entry.path)
        }
        return extracted
    }
}
