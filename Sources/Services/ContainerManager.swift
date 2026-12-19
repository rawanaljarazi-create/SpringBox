import Foundation
import UIKit

final class ContainerManager {
    static let shared = ContainerManager()

    var documentsURL: URL { DarwinFS.shared.documentsURL }
    var darwinRootURL: URL { DarwinFS.shared.darwinRootURL }
    var jbRootURL: URL { DarwinFS.shared.jbRootURL }
    var themesURL: URL { DarwinFS.shared.themesURL }
    var dylibsURL: URL { DarwinFS.shared.dylibsURL }
    var dpkgURL: URL { DarwinFS.shared.dpkgURL }
    var preferencesURL: URL { DarwinFS.shared.preferencesURL }
    var tmpURL: URL { DarwinFS.shared.tmpURL }
    var sourcesListURL: URL { DarwinFS.shared.sourcesListURL }

    private var statusFileURL: URL { DarwinFS.shared.dpkgStatusJSONURL }
    private var tweakSettingsURL: URL { preferencesURL.appendingPathComponent("com.springbox.tweaks.json") }
    private var customWallpaperURL: URL { preferencesURL.appendingPathComponent("wallpaper.jpg") }
    private var customSourcesURL: URL { sourcesListURL.appendingPathComponent("springbox-sources.json") }

    private init() {
        _ = DarwinFS.shared
    }

    func bootstrapFilesystem() {
        DarwinFS.shared.bootstrapFilesystem()
    }

    // MARK: - Tweak Settings Persistence (JSON + real XML .plist under /var/jb/var/mobile/Library/Preferences)
    func loadTweakSettings() -> TweakSettings {
        guard let data = try? Data(contentsOf: tweakSettingsURL),
              let decoded = try? JSONDecoder().decode(TweakSettings.self, from: data) else {
            let defaults = TweakSettings()
            DarwinFS.shared.writePreferencesPlist(defaults)
            return defaults
        }
        DarwinFS.shared.writePreferencesPlist(decoded)
        return decoded
    }

    func saveTweakSettings(_ settings: TweakSettings) {
        if let data = try? JSONEncoder().encode(settings) {
            try? data.write(to: tweakSettingsURL, options: .atomic)
        }
        DarwinFS.shared.writePreferencesPlist(settings)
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

    // MARK: - Installed Packages (dpkg status + status.json)
    func loadInstalledPackages() -> [String: InstalledRecord] {
        guard let data = try? Data(contentsOf: statusFileURL),
              let decoded = try? JSONDecoder().decode([String: InstalledRecord].self, from: data) else {
            return [:]
        }
        DarwinFS.shared.writeDebianDpkgStatus(installed: decoded)
        return decoded
    }

    func saveInstalledPackages(_ map: [String: InstalledRecord]) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(map) {
            try? data.write(to: statusFileURL, options: .atomic)
        }
        DarwinFS.shared.writeDebianDpkgStatus(installed: map)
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
        if let enumerator = fm.enumerator(at: darwinRootURL, includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey]) {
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
