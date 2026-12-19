import Foundation
import UIKit
import zlib

struct GuestAppRecord: Identifiable, Codable, Equatable {
    var id: String { bundleId }
    let bundleId: String
    let displayName: String
    let version: String
    let appBundleRelPath: String   // relative to DarwinRoot, e.g. /var/jb/Applications/Foo.app
    let executableName: String
    let iconRelPath: String?       // relative to DarwinRoot
    let containerRelPath: String   // /var/jb/var/mobile/Containers/Data/Application/<bundleId>
    let patchDiagnostics: [String]
    let installedDate: Date
}

enum IPAError: LocalizedError {
    case invalidZip(String)
    case noAppBundleFound
    case missingInfoPlist
    case patchFailed(String)

    var errorDescription: String? {
        switch self {
        case .invalidZip(let m): return "Invalid .ipa archive: \(m)"
        case .noAppBundleFound: return "No Payload/*.app bundle found inside .ipa."
        case .missingInfoPlist: return "Guest .app is missing Info.plist or CFBundleExecutable."
        case .patchFailed(let m): return "Mach-O static patch failed: \(m)"
        }
    }
}

/// LiveContainer-style .ipa importer, pure-Swift ZIP extractor (zlib), and guest container manager.
final class IPAContainerManager {
    static let shared = IPAContainerManager()

    private let fm = FileManager.default
    private var registryURL: URL { DarwinFS.shared.url(forVirtualPath: "/var/jb/Applications/guest-apps.json") }
    private var appsDirURL: URL { DarwinFS.shared.url(forVirtualPath: "/var/jb/Applications") }

    private init() {}

    func loadGuestApps() -> [GuestAppRecord] {
        guard let data = try? Data(contentsOf: registryURL),
              let list = try? JSONDecoder().decode([GuestAppRecord].self, from: data) else {
            return []
        }
        return list
    }

    func saveGuestApps(_ list: [GuestAppRecord]) {
        if let data = try? JSONEncoder().encode(list) {
            try? data.write(to: registryURL, options: .atomic)
        }
    }

    func removeGuestApp(bundleId: String) {
        var list = loadGuestApps()
        if let idx = list.firstIndex(where: { $0.bundleId == bundleId }) {
            let rec = list[idx]
            try? fm.removeItem(at: DarwinFS.shared.url(forVirtualPath: rec.appBundleRelPath))
            try? fm.removeItem(at: DarwinFS.shared.url(forVirtualPath: rec.containerRelPath))
            list.remove(at: idx)
            saveGuestApps(list)
        }
    }

    func importIPA(from sourceURL: URL) throws -> GuestAppRecord {
        let accessed = sourceURL.startAccessingSecurityScopedResource()
        defer { if accessed { sourceURL.stopAccessingSecurityScopedResource() } }

        let data = try Data(contentsOf: sourceURL)
        let stagingDir = DarwinFS.shared.tmpURL.appendingPathComponent("ipa-stage-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: stagingDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: stagingDir) }

        try unzipData(data, to: stagingDir)

        // Locate Payload/*.app
        let payloadDir = stagingDir.appendingPathComponent("Payload", isDirectory: true)
        guard let payloadItems = try? fm.contentsOfDirectory(at: payloadDir, includingPropertiesForKeys: nil),
              let appURL = payloadItems.first(where: { $0.pathExtension.lowercased() == "app" }) else {
            throw IPAError.noAppBundleFound
        }

        let infoURL = appURL.appendingPathComponent("Info.plist")
        guard let plistData = try? Data(contentsOf: infoURL),
              let plist = try? PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any],
              let execName = plist["CFBundleExecutable"] as? String else {
            throw IPAError.missingInfoPlist
        }

        let bundleId = (plist["CFBundleIdentifier"] as? String) ?? "com.guest.\(appURL.deletingPathExtension().lastPathComponent)"
        let displayName = (plist["CFBundleDisplayName"] as? String)
            ?? (plist["CFBundleName"] as? String)
            ?? appURL.deletingPathExtension().lastPathComponent
        let version = (plist["CFBundleShortVersionString"] as? String) ?? "1.0"

        // Move .app into /var/jb/Applications/<App>.app
        try fm.createDirectory(at: appsDirURL, withIntermediateDirectories: true)
        let destAppURL = appsDirURL.appendingPathComponent(appURL.lastPathComponent, isDirectory: true)
        try? fm.removeItem(at: destAppURL)
        try fm.moveItem(at: appURL, to: destAppURL)

        // Create guest sandbox container under /var/jb/var/mobile/Containers/Data/Application/<bundleId>
        let containerVirtual = "/var/jb/var/mobile/Containers/Data/Application/\(bundleId)"
        let containerURL = DarwinFS.shared.url(forVirtualPath: containerVirtual)
        for sub in ["Documents", "Library/Preferences", "Library/Caches", "tmp"] {
            try? fm.createDirectory(at: containerURL.appendingPathComponent(sub, isDirectory: true), withIntermediateDirectories: true)
        }

        // Run LiveContainer-style Mach-O static patch on the guest executable
        let execURL = destAppURL.appendingPathComponent(execName)
        let patchResult = LCMachOPatcher.patchExecutable(atPath: execURL.path)

        // Locate best app icon PNG inside .app bundle
        let iconRel = findIconRelPath(in: destAppURL, infoPlist: plist)

        let record = GuestAppRecord(
            bundleId: bundleId,
            displayName: displayName,
            version: version,
            appBundleRelPath: DarwinFS.shared.virtualPath(for: destAppURL),
            executableName: execName,
            iconRelPath: iconRel,
            containerRelPath: containerVirtual,
            patchDiagnostics: patchResult.diagnostics,
            installedDate: Date()
        )

        var list = loadGuestApps().filter { $0.bundleId != bundleId }
        list.append(record)
        saveGuestApps(list)
        return record
    }

    func launchGuestApp(_ record: GuestAppRecord) -> LCGuestLaunchResult {
        let appURL = DarwinFS.shared.url(forVirtualPath: record.appBundleRelPath)
        let execURL = appURL.appendingPathComponent(record.executableName)
        let containerURL = DarwinFS.shared.url(forVirtualPath: record.containerRelPath)
        return LCMachOPatcher.launchPatchedExecutable(
            atPath: execURL.path,
            appBundlePath: appURL.path,
            containerPath: containerURL.path
        )
    }

    private func findIconRelPath(in appURL: URL, infoPlist: [String: Any]) -> String? {
        var candidates: [String] = []
        if let icons = infoPlist["CFBundleIcons"] as? [String: Any],
           let primary = icons["CFBundlePrimaryIcon"] as? [String: Any],
           let files = primary["CFBundleIconFiles"] as? [String] {
            candidates.append(contentsOf: files.reversed())
        }
        if let iconFile = infoPlist["CFBundleIconFile"] as? String {
            candidates.append(iconFile)
        }

        guard let allFiles = try? fm.contentsOfDirectory(at: appURL, includingPropertiesForKeys: nil) else {
            return nil
        }
        let pngs = allFiles.filter { $0.pathExtension.lowercased() == "png" }

        for prefix in candidates {
            if let match = pngs.first(where: { $0.lastPathComponent.hasPrefix(prefix) }) {
                return DarwinFS.shared.virtualPath(for: match)
            }
        }
        if let fallback = pngs.first(where: { $0.lastPathComponent.lowercased().contains("appicon") }) {
            return DarwinFS.shared.virtualPath(for: fallback)
        }
        return nil
    }

    // MARK: - Pure-Swift ZIP Extractor (Store + Deflate via zlib)
    private func unzipData(_ data: Data, to destination: URL) throws {
        // Locate End of Central Directory (0x06054b50)
        let count = data.count
        guard count >= 22 else { throw IPAError.invalidZip("File too small") }
        let searchStart = max(0, count - 65557)
        var eocdOffset = -1
        for i in stride(from: count - 22, through: searchStart, by: -1) {
            if readU32(data, i) == 0x06054b50 {
                eocdOffset = i
                break
            }
        }
        guard eocdOffset >= 0 else { throw IPAError.invalidZip("Missing ZIP EOCD signature") }

        let totalEntries = Int(readU16(data, eocdOffset + 10))
        let cdOffset = Int(readU32(data, eocdOffset + 16))
        var cursor = cdOffset

        for _ in 0..<totalEntries {
            guard cursor + 46 <= count, readU32(data, cursor) == 0x02014b50 else { break }
            let method = readU16(data, cursor + 10)
            let compSize = Int(readU32(data, cursor + 20))
            let uncompSize = Int(readU32(data, cursor + 24))
            let nameLen = Int(readU16(data, cursor + 28))
            let extraLen = Int(readU16(data, cursor + 30))
            let commentLen = Int(readU16(data, cursor + 32))
            let localHeaderOffset = Int(readU32(data, cursor + 42))

            let nameStart = cursor + 46
            guard nameStart + nameLen <= count else { break }
            let nameData = data.subdata(in: nameStart..<(nameStart + nameLen))
            let entryName = String(data: nameData, encoding: .utf8) ?? ""
            cursor = nameStart + nameLen + extraLen + commentLen

            // Guard against zip-slip path traversal
            if entryName.isEmpty || entryName.contains("..") || entryName.hasPrefix("/") { continue }

            let targetURL = destination.appendingPathComponent(entryName)
            if entryName.hasSuffix("/") {
                try? fm.createDirectory(at: targetURL, withIntermediateDirectories: true)
                continue
            }

            // Read Local File Header (0x04034b50)
            guard localHeaderOffset + 30 <= count, readU32(data, localHeaderOffset) == 0x04034b50 else { continue }
            let lNameLen = Int(readU16(data, localHeaderOffset + 26))
            let lExtraLen = Int(readU16(data, localHeaderOffset + 28))
            let dataStart = localHeaderOffset + 30 + lNameLen + lExtraLen
            guard dataStart + compSize <= count else { continue }

            let payload = data.subdata(in: dataStart..<(dataStart + compSize))
            let outData: Data
            if method == 0 {
                outData = payload
            } else if method == 8 {
                outData = try rawInflate(payload, expectedSize: uncompSize)
            } else {
                continue
            }

            try? fm.createDirectory(at: targetURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? outData.write(to: targetURL, options: .atomic)
        }
    }

    private func rawInflate(_ input: Data, expectedSize: Int) throws -> Data {
        guard !input.isEmpty else { return Data() }
        var stream = z_stream()
        let status = inflateInit2_(&stream, -MAX_WBITS, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size))
        guard status == Z_OK else { throw IPAError.invalidZip("inflateInit2_ failed") }
        defer { inflateEnd(&stream) }

        var output = Data(capacity: max(expectedSize, 4096))
        let chunkSize = 65536
        var outBuf = [UInt8](repeating: 0, count: chunkSize)

        let ret: Int32 = input.withUnsafeBytes { rawIn in
            guard let base = rawIn.bindMemory(to: Bytef.self).baseAddress else { return Z_DATA_ERROR }
            stream.next_in = UnsafeMutablePointer(mutating: base)
            stream.avail_in = uInt(input.count)
            var r: Int32 = Z_OK
            while r == Z_OK {
                outBuf.withUnsafeMutableBytes { rawOut in
                    guard let outPtr = rawOut.bindMemory(to: Bytef.self).baseAddress else {
                        r = Z_MEM_ERROR
                        return
                    }
                    stream.next_out = outPtr
                    stream.avail_out = uInt(chunkSize)
                    r = inflate(&stream, Z_NO_FLUSH)
                    let produced = chunkSize - Int(stream.avail_out)
                    if produced > 0 { output.append(outPtr, count: produced) }
                }
            }
            return r
        }
        guard ret == Z_STREAM_END || ret == Z_OK else {
            throw IPAError.invalidZip("zlib raw inflate failed (\(ret))")
        }
        return output
    }

    private func readU16(_ data: Data, _ offset: Int) -> UInt16 {
        UInt16(data[offset]) | (UInt16(data[offset + 1]) << 8)
    }

    private func readU32(_ data: Data, _ offset: Int) -> UInt32 {
        UInt32(data[offset]) | (UInt32(data[offset + 1]) << 8) | (UInt32(data[offset + 2]) << 16) | (UInt32(data[offset + 3]) << 24)
    }
}
