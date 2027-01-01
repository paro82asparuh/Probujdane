import Foundation
import Compression

/// Минимален ZIP четец без външни зависимости.
/// Поддържа stored (0) и deflate (8), ZIP32 (без zip64), имена в UTF-8.
enum ZipError: LocalizedError {
    case notAZip
    case unsupported(String)
    case badEntry(String)
    case inflateFailed(String)
    case ioFailed(String)
    case tooLarge(String)

    var errorDescription: String? {
        switch self {
        case .notAZip: return "Файлът не е валиден ZIP архив."
        case .unsupported(let m): return "Неподдържан ZIP формат: \(m)"
        case .badEntry(let m): return "Повреден запис в архива: \(m)"
        case .inflateFailed(let m): return "Грешка при разкомпресиране: \(m)"
        case .ioFailed(let m): return "Грешка при запис: \(m)"
        case .tooLarge(let m): return "Архивът е отказан (защита срещу zip-bomb): \(m)"
        }
    }
}

final class ZipExtractor {

    struct Entry {
        let name: String
        let method: UInt16
        let compressedSize: UInt64
        let uncompressedSize: UInt64
        let localHeaderOffset: UInt64
    }

    /// Извлича архива в `directory`. Създава папки по пътя. Връща броя извлечени файлове.
    /// `progress` се вика на текущата опашка с 0…1.
    @discardableResult
    static func extract(zipURL: URL, to directory: URL, progress: ((Double) -> Void)? = nil) throws -> Int {
        let fm = FileManager.default
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)

        guard let input = try? FileHandle(forReadingFrom: zipURL) else {
            throw ZipError.ioFailed("не мога да отворя \(zipURL.lastPathComponent)")
        }
        defer { try? input.close() }

        let fileSize = try input.seekToEnd()
        guard fileSize > 22 else { throw ZipError.notAZip }

        // --- EOCD: четем последните до 65557 байта и търсим назад сигнатурата ---
        let tailLength = Int(min(fileSize, 65_557))
        try input.seek(toOffset: fileSize - UInt64(tailLength))
        guard let tail = try input.read(upToCount: tailLength), tail.count == tailLength else {
            throw ZipError.notAZip
        }
        let tailBytes = [UInt8](tail)
        var eocdIndex: Int?
        var i = tailBytes.count - 22
        while i >= 0 {
            if tailBytes[i] == 0x50, tailBytes[i + 1] == 0x4b, tailBytes[i + 2] == 0x05, tailBytes[i + 3] == 0x06 {
                eocdIndex = i
                break
            }
            i -= 1
        }
        guard let eocd = eocdIndex else { throw ZipError.notAZip }

        let totalEntries = Int(readU16(tailBytes, eocd + 10))
        let cdSize = UInt64(readU32(tailBytes, eocd + 12))
        let cdOffset = UInt64(readU32(tailBytes, eocd + 16))
        guard cdOffset != 0xFFFF_FFFF, cdSize != 0xFFFF_FFFF else {
            throw ZipError.unsupported("zip64")
        }
        guard cdOffset + cdSize <= fileSize else { throw ZipError.badEntry("central directory извън файла") }

        try input.seek(toOffset: cdOffset)
        guard let cdData = try input.read(upToCount: Int(cdSize)) else {
            throw ZipError.badEntry("не мога да прочета central directory")
        }
        let cd = [UInt8](cdData)

        // --- Разчитаме централната директория ---
        var entries: [Entry] = []
        entries.reserveCapacity(totalEntries)
        var p = 0
        while p + 46 <= cd.count {
            guard readU32(cd, p) == 0x0201_4b50 else { break }
            let flags = readU16(cd, p + 8)
            let method = readU16(cd, p + 10)
            let compressed = UInt64(readU32(cd, p + 20))
            let uncompressed = UInt64(readU32(cd, p + 24))
            let nameLen = Int(readU16(cd, p + 28))
            let extraLen = Int(readU16(cd, p + 30))
            let commentLen = Int(readU16(cd, p + 32))
            let localOffset = UInt64(readU32(cd, p + 42))
            let nameStart = p + 46
            guard nameStart + nameLen + extraLen + commentLen <= cd.count else {
                throw ZipError.badEntry("изрязан запис в central directory")
            }
            let nameBytes = Array(cd[nameStart..<(nameStart + nameLen)])
            let name = String(decoding: nameBytes, as: UTF8.self)
            if compressed == 0xFFFF_FFFF || uncompressed == 0xFFFF_FFFF || localOffset == 0xFFFF_FFFF {
                throw ZipError.unsupported("zip64 запис \(name)")
            }
            _ = flags
            entries.append(Entry(name: name, method: method, compressedSize: compressed,
                                 uncompressedSize: uncompressed, localHeaderOffset: localOffset))
            p = nameStart + nameLen + extraLen + commentLen
        }
        guard !entries.isEmpty else { throw ZipError.badEntry("празна central directory") }

        // Защита срещу zip-bomb: лимити за брой записи, общ размер и коефициент на компресия.
        let maxEntries = 8_000
        let maxTotalUncompressed: UInt64 = 2_500_000_000   // 2.5 GB
        let maxCompressionRatio: UInt64 = 50
        guard entries.count <= maxEntries else {
            throw ZipError.tooLarge("твърде много записи (\(entries.count))")
        }
        let uncompressedSum = entries.reduce(UInt64(0)) { $0 + $1.uncompressedSize }
        guard uncompressedSum <= maxTotalUncompressed else {
            throw ZipError.tooLarge("твърде голям обем (\(uncompressedSum / 1_000_000) MB)")
        }
        let compressedSum = entries.reduce(UInt64(0)) { $0 + $1.compressedSize }
        if compressedSum > 0, uncompressedSum / max(1, compressedSum) > maxCompressionRatio {
            throw ZipError.tooLarge("подозрителна компресия")
        }

        // --- Извличане ---
        var doneFiles = 0
        var processedBytes: UInt64 = 0
        let totalCompressed = max(UInt64(1), entries.reduce(UInt64(0)) { $0 + $1.compressedSize })

        for entry in entries {
            defer {
                processedBytes += entry.compressedSize
                progress?(Double(processedBytes) / Double(totalCompressed))
            }

            // Папки и macOS боклуци.
            if entry.name.hasSuffix("/") || entry.name.hasPrefix("__MACOSX/") { continue }

            // Сигурност срещу path traversal.
            let cleaned = entry.name.replacingOccurrences(of: "\\", with: "/")
            if cleaned.hasPrefix("/") || cleaned.split(separator: "/").contains("..") {
                throw ZipError.badEntry("опасен път: \(entry.name)")
            }

            let outURL = directory.appendingPathComponent(cleaned)
            try fm.createDirectory(at: outURL.deletingLastPathComponent(), withIntermediateDirectories: true)

            // Local header → отстъп на данните.
            try input.seek(toOffset: entry.localHeaderOffset)
            guard let lh = try input.read(upToCount: 30), lh.count == 30 else {
                throw ZipError.badEntry("липсва local header за \(entry.name)")
            }
            let lhBytes = [UInt8](lh)
            guard readU32(lhBytes, 0) == 0x0403_4b50 else {
                throw ZipError.badEntry("лоша сигнатура за \(entry.name)")
            }
            let lNameLen = Int(readU16(lhBytes, 26))
            let lExtraLen = Int(readU16(lhBytes, 28))
            let dataOffset = entry.localHeaderOffset + 30 + UInt64(lNameLen) + UInt64(lExtraLen)
            guard dataOffset + entry.compressedSize <= fileSize else {
                throw ZipError.badEntry("данни извън файла за \(entry.name)")
            }

            if fm.fileExists(atPath: outURL.path) { try? fm.removeItem(at: outURL) }
            fm.createFile(atPath: outURL.path, contents: nil)
            guard let output = try? FileHandle(forWritingTo: outURL) else {
                throw ZipError.ioFailed("не мога да пиша \(cleaned)")
            }
            defer { try? output.close() }
            try input.seek(toOffset: dataOffset)

            switch entry.method {
            case 0:
                try copyStored(input: input, output: output, length: entry.compressedSize)
            case 8:
                try inflate(input: input, inputLength: entry.compressedSize, output: output, name: entry.name)
            default:
                throw ZipError.unsupported("метод \(entry.method) за \(entry.name)")
            }

            let written = try output.seekToEnd()
            if entry.uncompressedSize > 0 && written != entry.uncompressedSize {
                throw ZipError.badEntry("\(entry.name): очаквани \(entry.uncompressedSize) B, записани \(written) B")
            }
            doneFiles += 1
        }
        progress?(1.0)
        return doneFiles
    }

    // MARK: - Stored

    private static func copyStored(input: FileHandle, output: FileHandle, length: UInt64) throws {
        var remaining = length
        let chunk = 1 << 20
        while remaining > 0 {
            let want = Int(min(UInt64(chunk), remaining))
            guard let data = try input.read(upToCount: want), !data.isEmpty else {
                throw ZipError.ioFailed("неочакван край на архива")
            }
            try output.write(contentsOf: data)
            remaining -= UInt64(data.count)
        }
    }

    // MARK: - Deflate (Compression framework, raw DEFLATE = COMPRESSION_ZLIB)

    private static func inflate(input: FileHandle, inputLength: UInt64, output: FileHandle, name: String) throws {
        let chunk = 1 << 20
        let inBuf = UnsafeMutablePointer<UInt8>.allocate(capacity: chunk)
        let outBuf = UnsafeMutablePointer<UInt8>.allocate(capacity: chunk)
        defer {
            inBuf.deallocate()
            outBuf.deallocate()
        }

        var stream = compression_stream(
            dst_ptr: outBuf, dst_size: chunk,
            src_ptr: inBuf, src_size: 0,
            state: nil
        )
        guard compression_stream_init(&stream, COMPRESSION_STREAM_DECODE, COMPRESSION_ZLIB) == COMPRESSION_STATUS_OK else {
            throw ZipError.inflateFailed("init за \(name)")
        }
        defer { compression_stream_destroy(&stream) }

        var remaining = inputLength
        var streamEnded = false

        while !streamEnded {
            // Четем нов вход само когато буферът е изчерпан. Когато входът свърши, но
            // изходът още не е изпразнен, продължаваме да викаме process с FINALIZE.
            if stream.src_size == 0 && remaining > 0 {
                let want = Int(min(UInt64(chunk), remaining))
                guard let data = try input.read(upToCount: want), !data.isEmpty else {
                    throw ZipError.ioFailed("неочакван край на компресирани данни за \(name)")
                }
                data.copyBytes(to: inBuf, count: data.count)
                remaining -= UInt64(data.count)
                stream.src_ptr = UnsafePointer(inBuf)
                stream.src_size = data.count
            }

            stream.dst_ptr = outBuf
            stream.dst_size = chunk
            let flags: Int32 = remaining == 0 ? Int32(COMPRESSION_STREAM_FINALIZE.rawValue) : 0
            let status = compression_stream_process(&stream, flags)
            let produced = chunk - stream.dst_size
            if produced > 0 {
                try output.write(contentsOf: Data(bytes: outBuf, count: produced))
            }
            switch status {
            case COMPRESSION_STATUS_END:
                streamEnded = true
            case COMPRESSION_STATUS_OK:
                if produced == 0 && stream.src_size == 0 && remaining == 0 {
                    streamEnded = true
                }
            default:
                throw ZipError.inflateFailed(name)
            }
        }
    }

    // MARK: - Little-endian helpers

    private static func readU16(_ b: [UInt8], _ off: Int) -> UInt16 {
        UInt16(b[off]) | (UInt16(b[off + 1]) << 8)
    }

    private static func readU32(_ b: [UInt8], _ off: Int) -> UInt32 {
        UInt32(b[off]) | (UInt32(b[off + 1]) << 8) | (UInt32(b[off + 2]) << 16) | (UInt32(b[off + 3]) << 24)
    }
}
