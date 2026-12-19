import Foundation
import UIKit

/// Real on-disk sandboxed Darwin-like rootless filesystem rooted at Documents/DarwinRoot/.
/// Maps virtual Unix paths (/, /var/jb, /etc, /tmp, /Applications, ...) directly to real
/// files and directories on disk via FileManager.
final class DarwinFS {
    static let shared = DarwinFS()

    let fm = FileManager.default
    let documentsURL: URL
    let darwinRootURL: URL

    var jbRootURL: URL { url(forVirtualPath: "/var/jb") }
    var dylibsURL: URL { url(forVirtualPath: "/var/jb/Library/MobileSubstrate/DynamicLibraries") }
    var dpkgURL: URL { url(forVirtualPath: "/var/jb/Library/dpkg") }
    var dpkgInfoURL: URL { url(forVirtualPath: "/var/jb/Library/dpkg/info") }
    var dpkgStatusURL: URL { url(forVirtualPath: "/var/jb/Library/dpkg/status") }
    var dpkgStatusJSONURL: URL { url(forVirtualPath: "/var/jb/Library/dpkg/status.json") }
    var themesURL: URL { url(forVirtualPath: "/var/jb/Library/Themes") }
    var prefBundlesURL: URL { url(forVirtualPath: "/var/jb/Library/PreferenceBundles") }
    var prefLoaderURL: URL { url(forVirtualPath: "/var/jb/Library/PreferenceLoader/Preferences") }
    var preferencesURL: URL { url(forVirtualPath: "/var/jb/var/mobile/Library/Preferences") }
    var sourcesListURL: URL { url(forVirtualPath: "/var/jb/etc/apt/sources.list.d") }
    var tmpURL: URL { url(forVirtualPath: "/var/jb/tmp") }

    private init() {
        documentsURL = fm.urls(for: .documentDirectory, in: .userDomainMask).first!
        darwinRootURL = documentsURL.appendingPathComponent("DarwinRoot", isDirectory: true)
        bootstrapFilesystem()
    }

    // MARK: - Virtual Path Resolution
    func normalizeVirtualPath(_ raw: String, cwd: String = "/var/jb") -> String {
        let expanded: String
        if raw == "~" {
            expanded = "/var/jb/var/mobile"
        } else if raw.hasPrefix("~/") {
            expanded = "/var/jb/var/mobile/" + raw.dropFirst(2)
        } else if raw.hasPrefix("/") {
            expanded = raw
        } else {
            let base = cwd.hasSuffix("/") ? cwd : cwd + "/"
            expanded = base + raw
        }

        var components: [String] = []
        for part in expanded.split(separator: "/") {
            if part == "." || part.isEmpty { continue }
            if part == ".." {
                if !components.isEmpty { components.removeLast() }
            } else {
                components.append(String(part))
            }
        }
        return "/" + components.joined(separator: "/")
    }

    func url(forVirtualPath raw: String, cwd: String = "/var/jb") -> URL {
        let norm = normalizeVirtualPath(raw, cwd: cwd)
        if norm == "/" { return darwinRootURL }
        let rel = String(norm.dropFirst())
        return darwinRootURL.appendingPathComponent(rel)
    }

    func virtualPath(for url: URL) -> String {
        let rootPath = darwinRootURL.standardizedFileURL.path
        let targetPath = url.standardizedFileURL.path
        if targetPath == rootPath { return "/" }
        if targetPath.hasPrefix(rootPath + "/") {
            return String(targetPath.dropFirst(rootPath.count))
        }
        return "/"
    }

    // MARK: - Bootstrap Real Darwin Rootless Hierarchy
    func bootstrapFilesystem() {
        let dirs = [
            "/var/jb/Library/MobileSubstrate/DynamicLibraries",
            "/var/jb/Library/dpkg/info",
            "/var/jb/Library/dpkg/updates",
            "/var/jb/Library/PreferenceBundles",
            "/var/jb/Library/PreferenceLoader/Preferences",
            "/var/jb/Library/Themes",
            "/var/jb/usr/bin",
            "/var/jb/usr/lib",
            "/var/jb/usr/share",
            "/var/jb/etc/apt/sources.list.d",
            "/var/jb/var/mobile/Documents",
            "/var/jb/var/mobile/Library/Preferences",
            "/var/jb/Applications",
            "/var/jb/tmp",
            "/Applications",
            "/etc",
            "/tmp",
            "/usr/bin",
            "/var/mobile/Documents",
            "/var/log",
        ]
        for d in dirs {
            try? fm.createDirectory(at: url(forVirtualPath: d), withIntermediateDirectories: true)
        }

        // Migrate any legacy Documents/var/jb files if present
        let legacyJB = documentsURL.appendingPathComponent("var/jb", isDirectory: true)
        if fm.fileExists(atPath: legacyJB.path) {
            let legacyStatus = legacyJB.appendingPathComponent("Library/dpkg/status.json")
            if fm.fileExists(atPath: legacyStatus.path) && !fm.fileExists(atPath: dpkgStatusJSONURL.path) {
                try? fm.copyItem(at: legacyStatus, to: dpkgStatusJSONURL)
            }
        }

        writeIfMissing("/etc/hosts", content: """
        ##
        # Host Database (SpringBox DarwinFS)
        ##
        127.0.0.1       localhost
        255.255.255.255 broadcasthost
        ::1             localhost
        """)

        writeIfMissing("/etc/profile", content: """
        export PATH="/var/jb/usr/bin:/var/jb/bin:/usr/bin:/bin"
        export HOME="/var/jb/var/mobile"
        export TERM="xterm-256color"
        export JBROOT="/var/jb"
        """)

        writeIfMissing("/var/jb/etc/motd", content: """
        SpringBox Rootless DarwinFS (/var/jb) — iOS arm64e
        SpringBoardHome.framework live sandboxed host active.
        """)

        writeIfMissing("/var/jb/etc/apt/sources.list.d/procursus.sources", content: """
        Types: deb
        URIs: https://apt.procurs.us/
        Suites: iphoneos-arm64/1900
        Components: main

        Types: deb
        URIs: https://repo.chariz.com/
        Suites: ./
        Components:

        Types: deb
        URIs: https://havoc.app/
        Suites: ./
        Components:
        """)

        writeIfMissing("/var/jb/README.txt", content: """
        SpringBox Real On-Disk Darwin-Like Filesystem (/var/jb)
        -------------------------------------------------------
        Rooted on disk at Documents/DarwinRoot/
        - /var/jb/Library/MobileSubstrate/DynamicLibraries/  -> Active tweak .dylib + .plist filters
        - /var/jb/Library/dpkg/status                        -> Debian/dpkg installed package database
        - /var/jb/Library/dpkg/info/*.list                   -> Installed package file manifests
        - /var/jb/Library/Themes/*.theme/IconBundles/        -> Snowboard icon themes
        - /var/jb/var/mobile/Library/Preferences/*.plist     -> PreferenceLoader XML plists
        """)

        // Real executable scripts/stubs in /var/jb/usr/bin
        let binTools = ["dpkg", "apt", "uicache", "sbreload", "killall", "otool", "sbprobe"]
        for tool in binTools {
            let path = "/var/jb/usr/bin/\(tool)"
            let u = url(forVirtualPath: path)
            if !fm.fileExists(atPath: u.path) {
                try? makeArm64MachOStub(imageName: tool, isDylib: false).write(to: u, options: .atomic)
            }
        }
    }

    private func writeIfMissing(_ virtualPath: String, content: String) {
        let u = url(forVirtualPath: virtualPath)
        if !fm.fileExists(atPath: u.path) {
            try? content.write(to: u, atomically: true, encoding: .utf8)
        }
    }

    // MARK: - Valid 64-bit arm64 Mach-O Stub Generator (for real .dylib / bin inspection)
    func makeArm64MachOStub(imageName: String, isDylib: Bool = true) -> Data {
        var data = Data(capacity: 128)
        func appendU32(_ v: UInt32) {
            var le = v.littleEndian
            withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
        }
        // mach_header_64 (32 bytes)
        appendU32(0xfeedfacf)                  // MH_MAGIC_64
        appendU32(0x0100000c)                  // CPU_TYPE_ARM64
        appendU32(0x00000002)                  // CPU_SUBTYPE_ARM64E
        appendU32(isDylib ? 0x00000006 : 0x00000002) // MH_DYLIB or MH_EXECUTE
        appendU32(1)                           // ncmds = 1 (LC_ID_DYLIB or LC_UUID)
        appendU32(56)                          // sizeofcmds
        appendU32(0x00100085)                  // flags: MH_NOUNDEFS | MH_DYLDLINK | MH_TWOLEVEL | MH_PIE
        appendU32(0)                           // reserved

        // LC_ID_DYLIB (0x0d) — 56 bytes
        appendU32(0x0000000d)
        appendU32(56)
        appendU32(24)                          // name offset
        appendU32(2)                           // timestamp
        appendU32(0x00010000)                  // current_version 1.0.0
        appendU32(0x00010000)                  // compatibility_version 1.0.0
        var nameBytes = Array(imageName.utf8.prefix(31))
        while nameBytes.count < 32 { nameBytes.append(0) }
        data.append(contentsOf: nameBytes)
        return data
    }

    func machOHeaderInfo(at url: URL) -> String {
        guard let data = try? Data(contentsOf: url), data.count >= 32 else {
            return "\(url.lastPathComponent): not a valid Mach-O binary"
        }
        let magic = data.withUnsafeBytes { $0.load(fromByteOffset: 0, as: UInt32.self) }
        let cputype = data.withUnsafeBytes { $0.load(fromByteOffset: 4, as: UInt32.self) }
        let cpusub = data.withUnsafeBytes { $0.load(fromByteOffset: 8, as: UInt32.self) }
        let filetype = data.withUnsafeBytes { $0.load(fromByteOffset: 12, as: UInt32.self) }
        let ncmds = data.withUnsafeBytes { $0.load(fromByteOffset: 16, as: UInt32.self) }
        let flags = data.withUnsafeBytes { $0.load(fromByteOffset: 24, as: UInt32.self) }

        guard magic == 0xfeedfacf || magic == 0xfeedface || magic == 0xcafebabe || magic == 0xbebafeca else {
            return "\(url.lastPathComponent): ASCII/data file (not Mach-O)"
        }
        let arch = (cputype == 0x0100000c) ? (cpusub == 2 ? "arm64e" : "arm64") : String(format: "0x%x", cputype)
        let ftName: String
        switch filetype {
        case 2: ftName = "MH_EXECUTE"
        case 6: ftName = "MH_DYLIB"
        case 8: ftName = "MH_BUNDLE"
        default: ftName = "type(\(filetype))"
        }
        return """
        Mach header (\(url.lastPathComponent)):
          magic:    0x\(String(format: "%08x", magic)) (MH_MAGIC_64)
          arch:     \(arch)
          filetype: \(ftName)
          ncmds:    \(ncmds)
          flags:    0x\(String(format: "%08x", flags))
        """
    }

    // MARK: - Tweak Dylib + Filter Plist + Dpkg Status Management
    func tweakBinaryBaseName(for packageId: String) -> String {
        let last = packageId.split(separator: ".").last.map(String.init) ?? packageId
        let cleaned = last.replacingOccurrences(of: "-", with: "")
        return cleaned.prefix(1).uppercased() + cleaned.dropFirst()
    }

    @discardableResult
    func installTweakArtifacts(packageId: String, name: String, version: String, section: String) -> [String] {
        let base = tweakBinaryBaseName(for: packageId)
        let dylibRel = "Library/MobileSubstrate/DynamicLibraries/\(base).dylib"
        let plistRel = "Library/MobileSubstrate/DynamicLibraries/\(base).plist"
        let prefPlistRel = "Library/PreferenceLoader/Preferences/\(base).plist"

        let dylibURL = jbRootURL.appendingPathComponent(dylibRel)
        let plistURL = jbRootURL.appendingPathComponent(plistRel)
        let prefEntryURL = jbRootURL.appendingPathComponent(prefPlistRel)

        if section.lowercased() != "themes" {
            let machO = makeArm64MachOStub(imageName: "@rpath/\(base).dylib", isDylib: true)
            try? machO.write(to: dylibURL, options: .atomic)

            let filterDict: [String: Any] = [
                "Filter": [
                    "Bundles": ["com.apple.springboard", "com.hashem.SpringBox"]
                ]
            ]
            if let plistData = try? PropertyListSerialization.data(fromPropertyList: filterDict, format: .xml, options: 0) {
                try? plistData.write(to: plistURL, options: .atomic)
            }

            let prefEntry: [String: Any] = [
                "entry": [
                    "bundle": "\(base)Prefs",
                    "cell": "PSLinkCell",
                    "detail": "\(base)RootListController",
                    "isController": true,
                    "label": name,
                    "packageId": packageId,
                    "version": version
                ]
            ]
            if let prefData = try? PropertyListSerialization.data(fromPropertyList: prefEntry, format: .xml, options: 0) {
                try? prefData.write(to: prefEntryURL, options: .atomic)
            }
        }

        let files = section.lowercased() == "themes" ? [] : [dylibRel, plistRel, prefPlistRel]
        let listURL = dpkgInfoURL.appendingPathComponent("\(packageId).list")
        let manifest = files.map { "/var/jb/" + $0 }.joined(separator: "\n") + "\n"
        try? manifest.write(to: listURL, atomically: true, encoding: .utf8)
        return files
    }

    func removeTweakArtifacts(packageId: String) {
        let base = tweakBinaryBaseName(for: packageId)
        let candidates = [
            dylibsURL.appendingPathComponent("\(base).dylib"),
            dylibsURL.appendingPathComponent("\(base).plist"),
            prefLoaderURL.appendingPathComponent("\(base).plist"),
            dpkgInfoURL.appendingPathComponent("\(packageId).list"),
        ]
        for u in candidates {
            try? fm.removeItem(at: u)
        }
    }

    func writeDebianDpkgStatus(installed: [String: InstalledRecord]) {
        var stanzas: [String] = []
        for rec in installed.values.sorted(by: { $0.packageId < $1.packageId }) {
            let stanza = """
            Package: \(rec.packageId)
            Status: install ok installed
            Priority: optional
            Section: \(rec.section)
            Installed-Size: 128
            Maintainer: SpringBox <root@springbox.local>
            Architecture: iphoneos-arm64
            Version: \(rec.version)
            Name: \(rec.name)
            Description: Installed in SpringBox rootless /var/jb container
            """
            stanzas.append(stanza)
        }
        let body = stanzas.joined(separator: "\n\n") + (stanzas.isEmpty ? "" : "\n")
        try? body.write(to: dpkgStatusURL, atomically: true, encoding: .utf8)
    }

    // MARK: - Real XML Preference Plists (/var/jb/var/mobile/Library/Preferences/)
    func writePreferencesPlist(_ settings: TweakSettings) {
        let plistURL = preferencesURL.appendingPathComponent("com.springbox.tweaks.plist")
        let dict: [String: Any] = [
            "cylinderEnabled": settings.cylinderEnabled,
            "cylinderEffect": settings.cylinderEffect.rawValue,
            "fiveIconDockEnabled": settings.fiveIconDockEnabled,
            "floatingDockEnabled": settings.floatingDockEnabled,
            "snowboardEnabled": settings.snowboardEnabled,
            "activeThemeId": settings.activeThemeId,
            "colorBadgesEnabled": settings.colorBadgesEnabled,
            "badgeColorMode": settings.badgeColorMode.rawValue,
            "zeppelinEnabled": settings.zeppelinEnabled,
            "carrierText": settings.carrierText,
            "jellyfishEnabled": settings.jellyfishEnabled,
            "lockClockStyle": settings.lockClockStyle.rawValue,
            "noLabelsEnabled": settings.noLabelsEnabled,
            "atriaEnabled": settings.atriaEnabled,
            "gridColumns": settings.gridColumns,
            "darkModeEnabled": settings.darkModeEnabled,
            "wallpaperId": settings.wallpaperId,
            "iconCornerRadius": settings.iconCornerRadius,
        ]
        if let data = try? PropertyListSerialization.data(fromPropertyList: dict, format: .xml, options: 0) {
            try? data.write(to: plistURL, options: .atomic)
        }
    }

    func activeDylibNames() -> [String] {
        guard let items = try? fm.contentsOfDirectory(at: dylibsURL, includingPropertiesForKeys: nil) else {
            return []
        }
        return items.filter { $0.pathExtension == "dylib" }.map(\.lastPathComponent).sorted()
    }
}
