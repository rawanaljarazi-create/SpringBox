import SwiftUI
import UIKit

@MainActor
final class SpringBoardState: ObservableObject {
    @Published var settings: TweakSettings {
        didSet {
            ContainerManager.shared.saveTweakSettings(settings)
        }
    }

    @Published var apps: [AppIconItem]
    @Published var activeApp: BuiltInApp? = nil
    @Published var isLocked: Bool = false
    @Published var showControlCenter: Bool = false
    @Published var isJiggling: Bool = false
    @Published var isRespringing: Bool = false
    @Published var currentPage: Int = 0

    @Published var installedPackages: [String: InstalledRecord]
    @Published var availableThemes: [SnowboardTheme] = []
    @Published var customWallpaperImage: UIImage? = nil
    @Published var guestApps: [GuestAppRecord] = []
    @Published var activeGuestRecord: GuestAppRecord? = nil
    @Published var activeGuestLaunchResult: LCGuestLaunchResult? = nil

    init() {
        let cm = ContainerManager.shared
        self.settings = cm.loadTweakSettings()
        self.customWallpaperImage = cm.loadCustomWallpaper()

        var installed = cm.loadInstalledPackages()
        // Pre-install core default tweaks on very first launch so SpringBoard feels alive immediately
        if installed.isEmpty {
            let defaults: [(String, String, String, String)] = [
                ("com.springbox.tweak.cylinder", "Cylinder Reborn", "1.2.0", "Tweaks"),
                ("com.springbox.tweak.snowboard", "Snowboard", "1.5.4", "Tweaks"),
                ("com.springbox.tweak.zeppelin", "Zeppelin", "2.1.0", "Tweaks"),
                ("com.springbox.tweak.jellyfish", "Jellyfish", "1.6.4", "Tweaks"),
            ]
            for (id, name, ver, sec) in defaults {
                let files = DarwinFS.shared.installTweakArtifacts(packageId: id, name: name, version: ver, section: sec)
                installed[id] = InstalledRecord(
                    packageId: id,
                    name: name,
                    version: ver,
                    section: sec,
                    installedDate: Date(),
                    extractedFiles: files,
                    isBuiltIn: true,
                    sourceURL: "springbox://builtin"
                )
            }
            cm.saveInstalledPackages(installed)
        }
        // Ensure every installed package has its on-disk .dylib/.plist/dpkg artifacts
        for rec in installed.values {
            let base = DarwinFS.shared.tweakBinaryBaseName(for: rec.packageId)
            let dylibPath = DarwinFS.shared.dylibsURL.appendingPathComponent("\(base).dylib").path
            if rec.section.lowercased() != "themes" && !FileManager.default.fileExists(atPath: dylibPath) {
                _ = DarwinFS.shared.installTweakArtifacts(packageId: rec.packageId, name: rec.name, version: rec.version, section: rec.section)
            }
        }
        DarwinFS.shared.writeDebianDpkgStatus(installed: installed)
        self.installedPackages = installed
        let loadedGuests = IPAContainerManager.shared.loadGuestApps()
        self.guestApps = loadedGuests
        self.apps = SpringBoardState.mergedApps(guestApps: loadedGuests)
        self.availableThemes = cm.discoverThemes(installed: installed)
    }

    static func mergedApps(guestApps: [GuestAppRecord]) -> [AppIconItem] {
        var list = defaultApps()
        for guest in guestApps {
            list.append(AppIconItem(
                id: "guest-\(guest.bundleId)",
                bundleId: guest.bundleId,
                name: guest.displayName,
                systemImage: "app.dashed",
                colorHex: "6366F1",
                secondaryColorHex: "3B82F6",
                action: .guestApp(guest.bundleId),
                badgeCount: 0,
                page: 1,
                isDock: false,
                isHidden: false,
                customIconPath: guest.iconRelPath
            ))
        }
        return list
    }

    static func defaultApps() -> [AppIconItem] {
        [
            // Page 0
            AppIconItem(id: "sileo", bundleId: "org.coolstar.sileo", name: "Sileo", systemImage: "shippingbox.fill", colorHex: "2CB1BC", secondaryColorHex: "0E7490", action: .builtIn(.sileo), badgeCount: 2, page: 0, isDock: true),
            AppIconItem(id: "filza", bundleId: "com.tigisoftware.Filza", name: "Filza", systemImage: "folder.fill", colorHex: "3B82F6", secondaryColorHex: "1D4ED8", action: .builtIn(.filza), badgeCount: 0, page: 0, isDock: true),
            AppIconItem(id: "settings", bundleId: "com.apple.Preferences", name: "Settings", systemImage: "gearshape.fill", colorHex: "64748B", secondaryColorHex: "334155", action: .builtIn(.settings), badgeCount: 1, page: 0, isDock: true),
            AppIconItem(id: "terminal", bundleId: "com.springbox.terminal", name: "Terminal", systemImage: "terminal.fill", colorHex: "18181B", secondaryColorHex: "27272A", action: .builtIn(.terminal), badgeCount: 0, page: 0, isDock: true),
            AppIconItem(id: "safari", bundleId: "com.apple.mobilesafari", name: "Safari", systemImage: "safari.fill", colorHex: "0EA5E9", secondaryColorHex: "0369A1", action: .urlScheme("https://apple.com"), badgeCount: 0, page: 0, isDock: false),
            AppIconItem(id: "notes", bundleId: "com.apple.mobilenotes", name: "Notes", systemImage: "note.text", colorHex: "F59E0B", secondaryColorHex: "D97706", action: .builtIn(.notes), badgeCount: 0, page: 0, isDock: false),

            AppIconItem(id: "calculator", bundleId: "com.apple.calculator", name: "Calculator", systemImage: "plus.forwardslash.minus", colorHex: "27272A", secondaryColorHex: "F97316", action: .builtIn(.calculator), badgeCount: 0, page: 0, isDock: false),
            AppIconItem(id: "youtube", bundleId: "com.google.ios.youtube", name: "YouTube", systemImage: "play.rectangle.fill", colorHex: "EF4444", secondaryColorHex: "B91C1C", action: .urlScheme("youtube://"), badgeCount: 3, page: 0, isDock: false),
            AppIconItem(id: "discord", bundleId: "com.hammerandchisel.discord", name: "Discord", systemImage: "bubble.left.and.bubble.right.fill", colorHex: "5865F2", secondaryColorHex: "4338CA", action: .urlScheme("discord://"), badgeCount: 5, page: 0, isDock: false),
            AppIconItem(id: "spotify", bundleId: "com.spotify.client", name: "Spotify", systemImage: "waveform", colorHex: "22C55E", secondaryColorHex: "15803D", action: .urlScheme("spotify://"), badgeCount: 0, page: 0, isDock: false),
            AppIconItem(id: "photos", bundleId: "com.apple.mobileslideshow", name: "Photos", systemImage: "photo.on.rectangle.angled", colorHex: "EC4899", secondaryColorHex: "8B5CF6", action: .urlScheme("photos-redirect://"), badgeCount: 0, page: 0, isDock: false),
            AppIconItem(id: "music", bundleId: "com.apple.Music", name: "Music", systemImage: "music.note", colorHex: "FB7185", secondaryColorHex: "E11D48", action: .urlScheme("music://"), badgeCount: 0, page: 0, isDock: false),
            AppIconItem(id: "maps", bundleId: "com.apple.Maps", name: "Maps", systemImage: "map.fill", colorHex: "10B981", secondaryColorHex: "0284C7", action: .urlScheme("maps://"), badgeCount: 0, page: 0, isDock: false),
            AppIconItem(id: "ios-settings", bundleId: "com.apple.Preferences.real", name: "iOS Prefs", systemImage: "slider.horizontal.3", colorHex: "475569", secondaryColorHex: "1E293B", action: .urlScheme("App-Prefs://"), badgeCount: 0, page: 0, isDock: false),

            // Page 1
            AppIconItem(id: "instagram", bundleId: "com.burbn.instagram", name: "Instagram", systemImage: "camera.aperture", colorHex: "F43F5E", secondaryColorHex: "9333EA", action: .urlScheme("instagram://"), badgeCount: 1, page: 1, isDock: false),
            AppIconItem(id: "x-app", bundleId: "com.atebits.Tweetie2", name: "X", systemImage: "at", colorHex: "09090B", secondaryColorHex: "27272A", action: .urlScheme("twitter://"), badgeCount: 4, page: 1, isDock: false),
            AppIconItem(id: "shortcuts", bundleId: "com.apple.shortcuts", name: "Shortcuts", systemImage: "square.stack.3d.up.fill", colorHex: "6366F1", secondaryColorHex: "EC4899", action: .urlScheme("shortcuts://"), badgeCount: 0, page: 1, isDock: false),
            AppIconItem(id: "sileo-page2", bundleId: "org.coolstar.sileo.alt", name: "Repos", systemImage: "globe.badge.chevron.backward", colorHex: "14B8A6", secondaryColorHex: "0F766E", action: .builtIn(.sileo), badgeCount: 0, page: 1, isDock: false),
            AppIconItem(id: "filza-page2", bundleId: "com.tigisoftware.Filza.alt", name: "Container", systemImage: "internaldrive.fill", colorHex: "2563EB", secondaryColorHex: "1E40AF", action: .builtIn(.filza), badgeCount: 0, page: 1, isDock: false),
            AppIconItem(id: "terminal-page2", bundleId: "com.springbox.terminal.alt", name: "NewTerm", systemImage: "chevron.left.forwardslash.chevron.right", colorHex: "111827", secondaryColorHex: "059669", action: .builtIn(.terminal), badgeCount: 0, page: 1, isDock: false),
            // Real iPhone apps (opened through their URL schemes)
            AppIconItem(id: "real-messages", bundleId: "com.apple.MobileSMS", name: "Messages", systemImage: "message.fill", colorHex: "34C759", secondaryColorHex: "248A3D", action: .urlScheme("sms:"), badgeCount: 0, page: 1, isDock: false),
            AppIconItem(id: "real-phone", bundleId: "com.apple.mobilephone", name: "Phone", systemImage: "phone.fill", colorHex: "34C759", secondaryColorHex: "248A3D", action: .urlScheme("tel:"), badgeCount: 0, page: 1, isDock: false),
            AppIconItem(id: "real-mail", bundleId: "com.apple.mobilemail", name: "Mail", systemImage: "envelope.fill", colorHex: "1D8BF1", secondaryColorHex: "0A5DC2", action: .urlScheme("mailto:"), badgeCount: 0, page: 1, isDock: false),
            AppIconItem(id: "real-calendar", bundleId: "com.apple.mobilecal", name: "Calendar", systemImage: "calendar", colorHex: "FFFFFF", secondaryColorHex: "F2F2F7", action: .urlScheme("calshow:"), badgeCount: 0, page: 1, isDock: false),
            AppIconItem(id: "real-notes", bundleId: "com.apple.mobilenotes.real", name: "iOS Notes", systemImage: "note.text", colorHex: "F7CE46", secondaryColorHex: "E0A800", action: .urlScheme("mobilenotes:"), badgeCount: 0, page: 1, isDock: false),
            AppIconItem(id: "real-camera", bundleId: "com.apple.camera", name: "Camera", systemImage: "camera.fill", colorHex: "8E8E93", secondaryColorHex: "3A3A3C", action: .urlScheme("camera:"), badgeCount: 0, page: 1, isDock: false),

            AppIconItem(id: "real-sb", bundleId: "com.springbox.realsb", name: "Real SB", systemImage: "square.grid.3x3.square", colorHex: "0A84FF", secondaryColorHex: "5E5CE6", action: .builtIn(.realSB), badgeCount: 0, page: 1, isDock: false),

            // Page 2
            AppIconItem(id: "notes-p3", bundleId: "com.apple.mobilenotes.p3", name: "Scratchpad", systemImage: "pencil.and.outline", colorHex: "FBBF24", secondaryColorHex: "B45309", action: .builtIn(.notes), badgeCount: 0, page: 2, isDock: false),
            AppIconItem(id: "calc-p3", bundleId: "com.apple.calculator.p3", name: "Math", systemImage: "function", colorHex: "3F3F46", secondaryColorHex: "EA580C", action: .builtIn(.calculator), badgeCount: 0, page: 2, isDock: false),
            AppIconItem(id: "prefs-p3", bundleId: "com.apple.Preferences.p3", name: "Tweaks", systemImage: "wand.and.stars", colorHex: "8B5CF6", secondaryColorHex: "4C1D95", action: .builtIn(.settings), badgeCount: 0, page: 2, isDock: false),
            AppIconItem(id: "safari-p3", bundleId: "com.apple.mobilesafari.p3", name: "Web", systemImage: "network", colorHex: "0284C7", secondaryColorHex: "0369A1", action: .urlScheme("https://sileo.app"), badgeCount: 0, page: 2, isDock: false),
        ]
    }

    var effectiveDockCount: Int {
        if isTweakInstalled("com.springbox.tweak.fiveicondock") && settings.fiveIconDockEnabled {
            return min(max(settings.dockCount, 4), 6)
        }
        return 4
    }

    var dockApps: [AppIconItem] {
        Array(apps.filter { $0.isDock && !$0.isHidden }.prefix(effectiveDockCount))
    }

    var pageCount: Int { 3 }

    func appsForPage(_ page: Int) -> [AppIconItem] {
        apps.filter { !$0.isDock && !$0.isHidden && $0.page == page }
    }

    var activeTheme: SnowboardTheme {
        if isTweakInstalled("com.springbox.tweak.snowboard") && settings.snowboardEnabled {
            if let match = availableThemes.first(where: { $0.id == settings.activeThemeId }) {
                return match
            }
        }
        return availableThemes.first ?? SnowboardTheme(id: "default", name: "Default iOS", subtitle: "", isBuiltIn: true, bundlePath: nil, iconMap: [:])
    }

    func isTweakInstalled(_ packageId: String) -> Bool {
        installedPackages[packageId] != nil
    }

    func syncAfterPackageChange(_ updated: [String: InstalledRecord]) {
        self.installedPackages = updated
        ContainerManager.shared.saveInstalledPackages(updated)
        self.availableThemes = ContainerManager.shared.discoverThemes(installed: updated)

        // Automatically enable newly installed built-in tweaks for instant gratification!
        if updated["com.springbox.tweak.fiveicondock"] != nil && !settings.fiveIconDockEnabled {
            settings.fiveIconDockEnabled = true
            settings.dockCount = 5
        }
        if updated["com.springbox.tweak.floatingdock"] != nil {
            settings.floatingDockEnabled = true
        }
        if updated["com.springbox.tweak.colorbadges"] != nil {
            settings.colorBadgesEnabled = true
        }
        if updated["com.springbox.tweak.prysm"] != nil {
            settings.prysmEnabled = true
        }
        if updated["com.springbox.tweak.atria"] != nil {
            settings.atriaEnabled = true
        }
        if updated["com.springbox.tweak.nolabels"] != nil {
            settings.noLabelsEnabled = true
        }
    }

    func launch(_ item: AppIconItem) {
        guard !isJiggling else { return }
        switch item.action {
        case .builtIn(let app):
            withAnimation(.spring(response: 0.36, dampingFraction: 0.84)) {
                activeApp = app
            }
        case .urlScheme(let scheme):
            if let url = URL(string: scheme) {
                UIApplication.shared.open(url)
            }
        case .guestApp(let bundleId):
            launchGuestApp(bundleId: bundleId)
        }
    }

    func hideApp(_ item: AppIconItem) {
        if let idx = apps.firstIndex(where: { $0.id == item.id }) {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                apps[idx].isHidden = true
            }
        }
    }

    func moveApp(_ item: AppIconItem, offset: Int) {
        guard let idx = apps.firstIndex(where: { $0.id == item.id }) else { return }
        let target = idx + offset
        guard target >= 0 && target < apps.count else { return }
        withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
            apps.swapAt(idx, target)
        }
    }

    func restoreHiddenApps() {
        for i in apps.indices {
            apps[i].isHidden = false
        }
    }

    func setCustomWallpaper(_ image: UIImage) {
        customWallpaperImage = image
        ContainerManager.shared.saveCustomWallpaper(image)
        settings.useCustomWallpaper = true
    }

    func importLocalDeb(at sourceURL: URL) throws -> InstalledRecord {
        let accessed = sourceURL.startAccessingSecurityScopedResource()
        defer { if accessed { sourceURL.stopAccessingSecurityScopedResource() } }

        let tmpCopy = DarwinFS.shared.tmpURL.appendingPathComponent(sourceURL.lastPathComponent)
        try? FileManager.default.removeItem(at: tmpCopy)
        try FileManager.default.copyItem(at: sourceURL, to: tmpCopy)

        let res = try DebExtractor.extractDeb(at: tmpCopy, into: DarwinFS.shared.jbRootURL)
        let pkgId = res.controlFields["Package"] ?? sourceURL.deletingPathExtension().lastPathComponent
        let name = res.controlFields["Name"] ?? pkgId
        let ver = res.controlFields["Version"] ?? "1.0.0"
        let sec = res.controlFields["Section"] ?? "Tweaks"

        let listURL = DarwinFS.shared.dpkgInfoURL.appendingPathComponent("\(pkgId).list")
        let manifest = res.extractedFiles.map { "/var/jb/" + $0 }.joined(separator: "\n") + "\n"
        try? manifest.write(to: listURL, atomically: true, encoding: .utf8)

        let record = InstalledRecord(
            packageId: pkgId,
            name: name,
            version: ver,
            section: sec,
            installedDate: Date(),
            extractedFiles: res.extractedFiles,
            isBuiltIn: false,
            sourceURL: "file://local-deb"
        )
        var updated = installedPackages
        updated[pkgId] = record
        syncAfterPackageChange(updated)
        return record
    }

    func importGuestIPA(at url: URL) throws -> GuestAppRecord {
        let rec = try IPAContainerManager.shared.importIPA(from: url)
        self.guestApps = IPAContainerManager.shared.loadGuestApps()
        self.apps = SpringBoardState.mergedApps(guestApps: self.guestApps)
        return rec
    }

    func removeGuestApp(bundleId: String) {
        IPAContainerManager.shared.removeGuestApp(bundleId: bundleId)
        self.guestApps = IPAContainerManager.shared.loadGuestApps()
        self.apps = SpringBoardState.mergedApps(guestApps: self.guestApps)
        if activeGuestRecord?.bundleId == bundleId {
            activeGuestRecord = nil
            activeGuestLaunchResult = nil
        }
    }

    func launchGuestApp(bundleId: String) {
        guard let rec = guestApps.first(where: { $0.bundleId == bundleId }) else { return }
        let result = IPAContainerManager.shared.launchGuestApp(rec)
        activeGuestRecord = rec
        activeGuestLaunchResult = result
    }

    func respring() {
        showControlCenter = false
        isJiggling = false
        withAnimation(.easeIn(duration: 0.18)) {
            isRespringing = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.15) {
            self.activeApp = nil
            self.availableThemes = ContainerManager.shared.discoverThemes(installed: self.installedPackages)
            self.guestApps = IPAContainerManager.shared.loadGuestApps()
            self.apps = SpringBoardState.mergedApps(guestApps: self.guestApps)
            withAnimation(.easeOut(duration: 0.25)) {
                self.isRespringing = false
            }
        }
    }
}
