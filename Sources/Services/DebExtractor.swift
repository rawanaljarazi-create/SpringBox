import Foundation
import zlib
import Compression

enum DebError: LocalizedError {
    case invalidArchive(String)
    case decompressionFailed(String)
    case unsupportedCompression(String)
    case noDataArchive

    var errorDescription: String? {
        switch self {
        case .invalidArchive(let msg): return "Invalid .deb archive: \(msg)"
        case .decompressionFailed(let msg): return "Decompression failed: \(msg)"
        case .unsupportedCompression(let ext): return "Unsupported data archive compression (\(ext)). Saved raw .deb to /var/jb/tmp for inspection in Filza."
        case .noDataArchive: return "No data.tar.* entry found inside .deb."
        }
    }
}

struct DebExtractionResult {
    let extractedFiles: [String]
    let controlFields: [String: String]
    let warning: String?
}

enum DebExtractor {
    // MARK: - Gzip Decompression via zlib
    static func gunzip(_ data: Data) throws -> Data {
        guard !data.isEmpty else { return Data() }
        var stream = z_stream()
        let initStatus = inflateInit2_(&stream, MAX_WBITS + 32, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size))
        guard initStatus == Z_OK else {
            throw DebError.decompressionFailed("inflateInit2_ returned \(initStatus)")
        }
        defer { inflateEnd(&stream) }

        var output = Data()
        let chunkSize = 65536
        var outBuffer = [UInt8](repeating: 0, count: chunkSize)

        let status: Int32 = data.withUnsafeBytes { rawIn in
            guard let base = rawIn.bindMemory(to: Bytef.self).baseAddress else { return Z_DATA_ERROR }
            stream.next_in = UnsafeMutablePointer(mutating: base)
            stream.avail_in = uInt(data.count)

            var ret: Int32 = Z_OK
            while ret == Z_OK {
                outBuffer.withUnsafeMutableBytes { rawOut in
                    guard let outBase = rawOut.bindMemory(to: Bytef.self).baseAddress else {
                        ret = Z_MEM_ERROR
                        return
                    }
                    stream.next_out = outBase
                    stream.avail_out = uInt(chunkSize)
                    ret = inflate(&stream, Z_NO_FLUSH)
                    let produced = chunkSize - Int(stream.avail_out)
                    if produced > 0 {
                        output.append(outBase, count: produced)
                    }
                }
            }
            return ret
        }

        if status != Z_STREAM_END && status != Z_OK {
            throw DebError.decompressionFailed("zlib inflate error \(status)")
        }
        return output
    }

    // MARK: - LZMA Decompression via Apple Compression framework
    static func decompressLZMA(_ data: Data) throws -> Data {
        guard !data.isEmpty else { return Data() }
        var output = Data()
        let bufferSize = 65536
        let dstBuffer = UnsafeMutablePointer<UInt8>.allocate(capacity: bufferSize)
        defer { dstBuffer.deallocate() }

        let dummySrc = UnsafeMutablePointer<UInt8>.allocate(capacity: 1)
        defer { dummySrc.deallocate() }
        var stream = compression_stream(
            dst_ptr: dstBuffer,
            dst_size: bufferSize,
            src_ptr: dummySrc,
            src_size: 0,
            state: nil
        )
        let initStatus = compression_stream_init(&stream, COMPRESSION_STREAM_DECODE, COMPRESSION_LZMA)
        guard initStatus == COMPRESSION_STATUS_OK else {
            throw DebError.decompressionFailed("LZMA init failed")
        }
        defer { compression_stream_destroy(&stream) }

        let result: compression_status = data.withUnsafeBytes { rawIn in
            guard let base = rawIn.bindMemory(to: UInt8.self).baseAddress else { return COMPRESSION_STATUS_ERROR }
            stream.src_ptr = base
            stream.src_size = data.count

            while true {
                stream.dst_ptr = dstBuffer
                stream.dst_size = bufferSize
                let status = compression_stream_process(&stream, Int32(COMPRESSION_STREAM_FINALIZE.rawValue))
                let produced = bufferSize - stream.dst_size
                if produced > 0 {
                    output.append(dstBuffer, count: produced)
                }
                if status == COMPRESSION_STATUS_END {
                    return status
                }
                if status == COMPRESSION_STATUS_ERROR {
                    return status
                }
                if produced == 0 && stream.src_size == 0 {
                    return COMPRESSION_STATUS_END
                }
            }
        }
        guard result == COMPRESSION_STATUS_END else {
            throw DebError.decompressionFailed("LZMA decode failed")
        }
        return output
    }

    // MARK: - AR Archive Reader (.deb)
    static func parseArEntries(_ data: Data) throws -> [(name: String, content: Data)] {
        let magic = Data("!<arch>\n".utf8)
        guard data.count >= 8, data.prefix(8) == magic else {
            throw DebError.invalidArchive("Missing !<arch> header")
        }

        var entries: [(String, Data)] = []
        var offset = 8
        while offset + 60 <= data.count {
            let header = data.subdata(in: offset..<(offset + 60))
            offset += 60

            let rawName = String(data: header.subdata(in: 0..<16), encoding: .ascii) ?? ""
            var name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
            if name.hasSuffix("/") { name.removeLast() }

            let rawSize = String(data: header.subdata(in: 48..<58), encoding: .ascii) ?? ""
            guard let size = Int(rawSize.trimmingCharacters(in: .whitespacesAndNewlines)), size >= 0 else {
                throw DebError.invalidArchive("Corrupt size in ar header for \(name)")
            }
            guard offset + size <= data.count else {
                throw DebError.invalidArchive("Truncated ar entry \(name)")
            }

            let content = data.subdata(in: offset..<(offset + size))
            entries.append((name, content))
            offset += size
            if offset % 2 == 1 { offset += 1 }
        }
        return entries
    }

    // MARK: - Extract .deb into rootURL (/var/jb)
    static func extractDeb(at debURL: URL, into rootURL: URL) throws -> DebExtractionResult {
        let data = try Data(contentsOf: debURL)
        let arEntries = try parseArEntries(data)

        var controlFields: [String: String] = [:]
        if let ctrlEntry = arEntries.first(where: { $0.name.hasPrefix("control.tar") }) {
            if let tarData = try? decompressTarEntry(name: ctrlEntry.name, data: ctrlEntry.content) {
                let files = parseTarEntries(tarData)
                if let controlFile = files.first(where: { $0.path.hasSuffix("control") }),
                   let text = String(data: controlFile.content, encoding: .utf8) {
                    controlFields = parseControlText(text)
                }
            }
        }

        guard let dataEntry = arEntries.first(where: { $0.name.hasPrefix("data.tar") }) else {
            throw DebError.noDataArchive
        }

        let tarData: Data
        do {
            tarData = try decompressTarEntry(name: dataEntry.name, data: dataEntry.content)
        } catch let err as DebError {
            if case .unsupportedCompression(let ext) = err {
                return DebExtractionResult(
                    extractedFiles: [],
                    controlFields: controlFields,
                    warning: "Package uses \(ext) compression. Raw .deb saved in /var/jb/tmp for Filza inspection."
                )
            }
            throw err
        }

        let tarFiles = parseTarEntries(tarData)
        let fm = FileManager.default
        var extractedPaths: [String] = []

        for entry in tarFiles {
            var rel = entry.path
            while rel.hasPrefix("./") { rel.removeFirst(2) }
            while rel.hasPrefix("/") { rel.removeFirst() }
            if rel.hasPrefix("var/jb/") {
                rel.removeFirst("var/jb/".count)
            }
            if rel.isEmpty || rel == "." || rel.contains("..") { continue }

            let destURL = rootURL.appendingPathComponent(rel)
            if entry.isDirectory {
                try? fm.createDirectory(at: destURL, withIntermediateDirectories: true)
            } else if entry.isRegularFile {
                try? fm.createDirectory(at: destURL.deletingLastPathComponent(), withIntermediateDirectories: true)
                try? entry.content.write(to: destURL, options: .atomic)
                extractedPaths.append(rel)
            }
        }

        return DebExtractionResult(extractedFiles: extractedPaths, controlFields: controlFields, warning: nil)
    }

    private static func decompressTarEntry(name: String, data: Data) throws -> Data {
        if name.hasSuffix(".tar") {
            return data
        } else if name.hasSuffix(".tar.gz") || name.hasSuffix(".tgz") {
            return try gunzip(data)
        } else if name.hasSuffix(".tar.xz") || name.hasSuffix(".tar.lzma") {
            return try decompressLZMA(data)
        } else {
            let ext = name.components(separatedBy: ".").last ?? name
            throw DebError.unsupportedCompression(".\(ext)")
        }
    }

    // MARK: - Pure Swift USTAR / PAX / GNU-LongName TAR Reader
    private struct TarEntry {
        let path: String
        let isDirectory: Bool
        let isRegularFile: Bool
        let content: Data
    }

    private static func parseTarEntries(_ data: Data) -> [TarEntry] {
        var results: [TarEntry] = []
        var offset = 0
        var nextLongPath: String? = nil

        while offset + 512 <= data.count {
            let header = data.subdata(in: offset..<(offset + 512))
            offset += 512

            // Zero block check
            if header.allSatisfy({ $0 == 0 }) { break }

            let namePart = readNullTerminatedString(header, start: 0, length: 100)
            let prefixPart = readNullTerminatedString(header, start: 345, length: 155)
            let sizeStr = readNullTerminatedString(header, start: 124, length: 12)
                .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "\0")))
            let size = Int(sizeStr, radix: 8) ?? 0
            let typeFlag = header[156]

            let fullPath: String
            if let overridePath = nextLongPath {
                fullPath = overridePath
                nextLongPath = nil
            } else if !prefixPart.isEmpty {
                fullPath = "\(prefixPart)/\(namePart)"
            } else {
                fullPath = namePart
            }

            guard offset + size <= data.count else { break }
            let fileData = data.subdata(in: offset..<(offset + size))
            let padded = ((size + 511) / 512) * 512
            offset += padded

            if typeFlag == UInt8(ascii: "L") {
                // GNU LongName
                nextLongPath = String(data: fileData, encoding: .utf8)?
                    .trimmingCharacters(in: CharacterSet(charactersIn: "\0\n\r"))
                continue
            } else if typeFlag == UInt8(ascii: "x") || typeFlag == UInt8(ascii: "g") {
                // PAX extended header
                if let paxText = String(data: fileData, encoding: .utf8) {
                    for line in paxText.components(separatedBy: "\n") {
                        if let range = line.range(of: " path=") {
                            nextLongPath = String(line[range.upperBound...])
                        }
                    }
                }
                continue
            }

            let isDir = typeFlag == UInt8(ascii: "5") || fullPath.hasSuffix("/")
            let isFile = typeFlag == 0 || typeFlag == UInt8(ascii: "0")
            results.append(TarEntry(path: fullPath, isDirectory: isDir, isRegularFile: isFile, content: fileData))
        }
        return results
    }

    private static func readNullTerminatedString(_ data: Data, start: Int, length: Int) -> String {
        guard start + length <= data.count else { return "" }
        let slice = data.subdata(in: start..<(start + length))
        let trimmed = slice.prefix { $0 != 0 }
        return String(data: trimmed, encoding: .utf8) ?? String(data: trimmed, encoding: .ascii) ?? ""
    }

    private static func parseControlText(_ text: String) -> [String: String] {
        var dict: [String: String] = [:]
        var lastKey: String?
        for line in text.components(separatedBy: .newlines) {
            if line.hasPrefix(" ") || line.hasPrefix("\t") {
                if let k = lastKey {
                    dict[k] = (dict[k] ?? "") + "\n" + line.trimmingCharacters(in: .whitespaces)
                }
            } else if let idx = line.firstIndex(of: ":") {
                let key = String(line[..<idx]).trimmingCharacters(in: .whitespaces)
                let val = String(line[line.index(after: idx)...]).trimmingCharacters(in: .whitespaces)
                dict[key] = val
                lastKey = key
            }
        }
        return dict
    }
}
