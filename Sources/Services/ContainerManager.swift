import Foundation
import UIKit

final class ContainerManager {
    static let shared = ContainerManager()

    let documentsURL: URL
    let jbRootURL: URL
    let themesURL: URL
    let dylibsURL: URL
    let dpkgURL: URL
    let preferencesURL: URL
    let tmpURL: URL
    let sourcesListURL: URL

    private let statusFileURL: URL
    private let tweakSettingsURL: URL
    private let customWallpaperURL: URL
    private let customSourcesURL: URL

    private init() {
        let fm = FileManager.default
        documentsURL = fm.urls(for: .documentDirectory, in: .userDomainMask).first!
        jbRootURL = documentsURL.appendingPathComponent("var/jb", isDirectory: true)
        themesURL = jbRootURL.appendingPathComponent("Library/Themes", isDirectory: true)
        dylibsURL = jbRootURL.appendingPathComponent("Library/MobileSubstrate/DynamicLibraries", isDirectory: true)
        dpkgURL = jbRootURL.appendingPathComponent("Library/dpkg", isDirectory: true)
        preferencesURL = jbRootURL.appendingPathComponent("var/mobile/Library/Preferences", isDirectory: true)
        tmpURL = jbRootURL.appendingPathComponent("tmp", isDirectory: true)
        sourcesListURL = jbRootURL.appendingPathComponent("etc/apt/sources.list.d", isDirectory: true)

        statusFileURL = dpkgURL.appendingPathComponent("status.json")
        tweakSettingsURL = preferencesURL.appendingPathComponent("com.springbox.tweaks.json")
        customWallpaperURL = preferencesURL.appendingPathComponent("wallpaper.jpg")
        customSourcesURL = sourcesListURL.appendingPathComponent("springbox-sources.json")

        bootstrapFilesystem()
    }

    func bootstrapFilesystem() {
        let fm = FileManager.default
        let dirs = [
            jbRootURL,
            themesURL,
            dylibsURL,
            dpkgURL,
            preferencesURL,
            tmpURL,
            sourcesListURL,
            jbRootURL.appendingPathComponent("usr/bin", isDirectory: true),
            jbRootURL.appendingPathComponent("usr/lib", isDirectory: true),
            jbRootURL.appendingPathComponent("Applications", isDirectory: true),
        ]
        for dir in dirs {
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }

        let readmeURL = jbRootURL.appendingPathComponent("README.txt")
        if !fm.fileExists(atPath: readmeURL.path) {
            let text = """
            SpringBox Sandboxed Rootless Container (/var/jb)
            -------------------------------------------------
            Packages installed via Containerized Sileo are unpacked here.
            - Library/Themes/*.theme/IconBundles/  -> Snowboard icon themes
            - Library/MobileSubstrate/DynamicLibraries/ -> Extracted .dylibs
            - Library/dpkg/status.json -> Installed package database
            - var/mobile/Library/Preferences/ -> Tweak preferences
            """
            try? text.write(to: readmeURL, atomically: true, encoding: .utf8)
        }
    }

    // MARK: - Tweak Settings Persistence
    func loadTweakSettings() -> TweakSettings {
        guard let data = try? Data(contentsOf: tweakSettingsURL),
              let decoded = try? JSONDecoder().decode(TweakSettings.self, from: data) else {
            return TweakSettings()
        }
        return decoded
    }

    func saveTweakSettings(_ settings: TweakSettings) {
        if let data = try? JSONEncoder().encode(settings) {
            try? data.write(to: tweakSettingsURL, options: .atomic)
        }
    }

    // MARK: - Custom Wallpaper
    func loadCustomWallpaper() -> UIImage? {
        guard let data = try? Data(contentsOf: customWallpaperURL) else { return nil }
        return UIImage(data: data)
    }

    func saveCustomWallpaper(_ image: UIImage) {
        if let data = image.jpegData(compressionQuality: 0.88) {
            try? data.write(to: customWallpaperURL, options: .atomic)
        }
    }

    // MARK: - Installed Packages (dpkg status.json)
    func loadInstalledPackages() -> [String: InstalledRecord] {
        guard let data = try? Data(contentsOf: statusFileURL),
              let decoded = try? JSONDecoder().decode([String: InstalledRecord].self, from: data) else {
            return [:]
        }
        return decoded
    }

    func saveInstalledPackages(_ map: [String: InstalledRecord]) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(map) {
            try? data.write(to: statusFileURL, options: .atomic)
        }
    }

    func removeExtractedFiles(_ relativePaths: [String]) {
        let fm = FileManager.default
        for rel in relativePaths {
            let url = jbRootURL.appendingPathComponent(rel)
            try? fm.removeItem(at: url)
        }
    }

    // MARK: - APT Sources Persistence
    func loadSources() -> [APTSource]? {
        guard let data = try? Data(contentsOf: customSourcesURL),
              let decoded = try? JSONDecoder().decode([APTSource].self, from: data) else {
            return nil
        }
        return decoded
    }

    func saveSources(_ sources: [APTSource]) {
        if let data = try? JSONEncoder().encode(sources) {
            try? data.write(to: customSourcesURL, options: .atomic)
        }
    }

    // MARK: - Snowboard Theme Discovery (Built-in + Real .deb IconBundles)
    func discoverThemes(installed: [String: InstalledRecord]) -> [SnowboardTheme] {
        var themes: [SnowboardTheme] = [
            SnowboardTheme(id: "default", name: "Default iOS", subtitle: "Clean native iOS squircles", isBuiltIn: true, bundlePath: nil, iconMap: [:]),
        ]

        let builtInThemeDefs: [(pkgId: String, themeId: String, name: String, sub: String)] = [
            ("com.springbox.theme.ios6", "ios6", "Classic iOS 6", "Glossy skeumorphic bevels & specular shine"),
            ("com.springbox.theme.neon", "neon", "Neon Dark", "Dark obsidian icons with glowing neon edges"),
            ("com.springbox.theme.pastel", "pastel", "Pastel Minimal", "Soft matte pastel icon palettes"),
            ("com.springbox.theme.monochrome", "monochrome", "Monochrome Glass", "Frosted silver & crystal monochrome glyphs"),
        ]

        for def in builtInThemeDefs {
            if installed[def.pkgId] != nil {
                themes.append(SnowboardTheme(
                    id: def.themeId,
                    name: def.name,
                    subtitle: def.sub,
                    isBuiltIn: true,
                    bundlePath: nil,
                    iconMap: [:]
                ))
            }
        }

        // Scan /var/jb/Library/Themes/*.theme/IconBundles/*.png
        let fm = FileManager.default
        if let items = try? fm.contentsOfDirectory(at: themesURL, includingPropertiesForKeys: nil) {
            for item in items where item.pathExtension == "theme" {
                let iconBundles = item.appendingPathComponent("IconBundles", isDirectory: true)
                var iconMap: [String: String] = [:]
                if let pngs = try? fm.contentsOfDirectory(at: iconBundles, includingPropertiesForKeys: nil) {
                    for png in pngs where png.pathExtension.lowercased() == "png" {
                        let base = png.deletingPathExtension().lastPathComponent
                        let normalized = base
                            .replacingOccurrences(of: "-large", with: "")
                            .replacingOccurrences(of: "@3x", with: "")
                            .replacingOccurrences(of: "@2x", with: "")
                            .lowercased()
                        // Prefer @3x or -large over @2x if already present
                        if iconMap[normalized] == nil || base.contains("@3x") || base.contains("-large") {
                            iconMap[normalized] = png.path
                        }
                    }
                }
                if !iconMap.isEmpty {
                    let themeName = item.deletingPathExtension().lastPathComponent
                    themes.append(SnowboardTheme(
                        id: "deb:\(themeName)",
                        name: themeName,
                        subtitle: "\(iconMap.count) custom PNG icons (from .deb)",
                        isBuiltIn: false,
                        bundlePath: item.path,
                        iconMap: iconMap
                    ))
                }
            }
        }

        return themes
    }

    // MARK: - Container Stats
    func containerSummary() -> (fileCount: Int, totalBytes: Int64) {
        let fm = FileManager.default
        var count = 0
        var bytes: Int64 = 0
        if let enumerator = fm.enumerator(at: jbRootURL, includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey]) {
            for case let fileURL as URL in enumerator {
                if let vals = try? fileURL.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
                   vals.isRegularFile == true {
                    count += 1
                    bytes += Int64(vals.fileSize ?? 0)
                }
            }
        }
        return (count, bytes)
    }
}
