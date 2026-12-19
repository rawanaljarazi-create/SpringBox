import SwiftUI

@MainActor
final class SileoStore: ObservableObject {
    @Published var sources: [APTSource] = []
    @Published var remotePackages: [String: [APTPackage]] = [:] // source.id -> packages
    @Published var queue: [QueueAction] = []
    @Published var isRefreshing: Bool = false
    @Published var isProcessingQueue: Bool = false
    @Published var queueDone: Bool = false
    @Published var queueLogs: [String] = []
    @Published var queueProgress: Double = 0.0

    let builtInPackages: [APTPackage]

    init() {
        self.builtInPackages = SileoStore.makeBuiltInPackages()
        if let saved = ContainerManager.shared.loadSources(), !saved.isEmpty {
            self.sources = saved
        } else {
            self.sources = [
                APTSource(
                    id: "springbox-builtin",
                    name: "SpringBox Official",
                    url: "springbox://builtin",
                    suite: "./",
                    components: "",
                    isBuiltIn: true,
                    lastUpdated: Date(),
                    packageCount: SileoStore.makeBuiltInPackages().count,
                    iconSystemName: "shippingbox.fill",
                    lastError: nil
                ),
                APTSource(
                    id: "chariz",
                    name: "Chariz",
                    url: "https://repo.chariz.com",
                    suite: "./",
                    components: "",
                    isBuiltIn: false,
                    lastUpdated: nil,
                    packageCount: 0,
                    iconSystemName: "flame.fill",
                    lastError: nil
                ),
                APTSource(
                    id: "havoc",
                    name: "Havoc",
                    url: "https://havoc.app",
                    suite: "./",
                    components: "",
                    isBuiltIn: false,
                    lastUpdated: nil,
                    packageCount: 0,
                    iconSystemName: "bolt.circle.fill",
                    lastError: nil
                ),
            ]
            ContainerManager.shared.saveSources(self.sources)
        }
    }

    var allPackages: [APTPackage] {
        var list = builtInPackages
        for src in sources where !src.isBuiltIn {
            if let pkgs = remotePackages[src.id] {
                list.append(contentsOf: pkgs)
            }
        }
        return list
    }

    func packages(for source: APTSource) -> [APTPackage] {
        if source.isBuiltIn {
            return builtInPackages
        }
        return remotePackages[source.id] ?? []
    }

    func addSource(urlString: String, suite: String = "./", components: String = "") async {
        let normalized = APTService.shared.normalizedBaseURL(urlString)
        guard !normalized.isEmpty else { return }
        if sources.contains(where: { $0.url.lowercased() == normalized.lowercased() }) {
            return
        }
        let hostName = URL(string: normalized)?.host ?? normalized
        let newSrc = APTSource(
            id: UUID().uuidString,
            name: hostName,
            url: normalized,
            suite: suite.isEmpty ? "./" : suite,
            components: components,
            isBuiltIn: false,
            lastUpdated: nil,
            packageCount: 0,
            iconSystemName: "globe",
            lastError: nil
        )
        sources.append(newSrc)
        ContainerManager.shared.saveSources(sources)
        await refreshSource(newSrc)
    }

    func removeSource(_ source: APTSource) {
        guard !source.isBuiltIn else { return }
        sources.removeAll { $0.id == source.id }
        remotePackages[source.id] = nil
        ContainerManager.shared.saveSources(sources)
    }

    func refreshAllSources() async {
        isRefreshing = true
        defer { isRefreshing = false }
        for src in sources where !src.isBuiltIn {
            await refreshSource(src)
        }
    }

    func refreshSource(_ source: APTSource) async {
        guard !source.isBuiltIn else { return }
        do {
            let (repoName, pkgs) = try await APTService.shared.fetchRepository(source: source)
            remotePackages[source.id] = pkgs
            if let idx = sources.firstIndex(where: { $0.id == source.id }) {
                sources[idx].name = repoName
                sources[idx].packageCount = pkgs.count
                sources[idx].lastUpdated = Date()
                sources[idx].lastError = nil
            }
        } catch {
            if let idx = sources.firstIndex(where: { $0.id == source.id }) {
                sources[idx].lastError = error.localizedDescription
            }
        }
        ContainerManager.shared.saveSources(sources)
    }

    // MARK: - Queue Management
    func enqueueInstall(_ pkg: APTPackage) {
        if queue.contains(where: { $0.packageId == pkg.packageId }) { return }
        queue.append(.install(pkg))
    }

    func enqueueRemove(_ record: InstalledRecord) {
        if queue.contains(where: { $0.packageId == record.packageId }) { return }
        queue.append(.remove(record))
    }

    func removeFromQueue(_ action: QueueAction) {
        queue.removeAll { $0.id == action.id }
    }

    func clearQueue() {
        queue.removeAll()
        queueLogs.removeAll()
        queueProgress = 0
        queueDone = false
    }

    func executeQueue(springBoard: SpringBoardState) async {
        guard !queue.isEmpty, !isProcessingQueue else { return }
        isProcessingQueue = true
        queueDone = false
        queueLogs = ["$ apt-get --root=/var/jb process-queue (\(queue.count) operation(s))"]
        queueProgress = 0.05

        var installed = springBoard.installedPackages
        let total = Double(queue.count)

        for (index, action) in queue.enumerated() {
            switch action {
            case .install(let pkg):
                queueLogs.append("-> Preparing to install \(pkg.name) (\(pkg.version))...")
                if pkg.isBuiltIn {
                    try? await Task.sleep(nanoseconds: 240_000_000)
                    let artifacts = DarwinFS.shared.installTweakArtifacts(
                        packageId: pkg.packageId,
                        name: pkg.name,
                        version: pkg.version,
                        section: pkg.section
                    )
                    let record = InstalledRecord(
                        packageId: pkg.packageId,
                        name: pkg.name,
                        version: pkg.version,
                        section: pkg.section,
                        installedDate: Date(),
                        extractedFiles: artifacts,
                        isBuiltIn: true,
                        sourceURL: pkg.sourceURL
                    )
                    installed[pkg.packageId] = record
                    queueLogs.append("   Unpacking \(pkg.packageId) (\(pkg.version)) into /var/jb...")
                    for f in artifacts {
                        queueLogs.append("     + /var/jb/\(f)")
                    }
                    queueLogs.append("   [OK] Installed \(pkg.name) (updated /var/jb/Library/dpkg/status)")
                } else {
                    let safeName = pkg.packageId.replacingOccurrences(of: "/", with: "_")
                    let debDest = ContainerManager.shared.tmpURL.appendingPathComponent("\(safeName)_\(pkg.version).deb")
                    do {
                        queueLogs.append("   GET \(pkg.sourceURL)/\(pkg.filename ?? "")")
                        try await APTService.shared.downloadDeb(for: pkg, to: debDest)
                        let fileSize = (try? FileManager.default.attributesOfItem(atPath: debDest.path)[.size] as? Int64) ?? 0
                        queueLogs.append("   Downloaded \(ByteCountFormatter.string(fromByteCount: fileSize, countStyle: .file)) -> /var/jb/tmp/\(debDest.lastPathComponent)")
                        queueLogs.append("   Unpacking .deb into /var/jb/...")

                        let res = try DebExtractor.extractDeb(at: debDest, into: ContainerManager.shared.jbRootURL)
                        if let warn = res.warning {
                            queueLogs.append("   [NOTE] \(warn)")
                        } else {
                            queueLogs.append("   Extracted \(res.extractedFiles.count) file(s) into /var/jb/")
                            if res.extractedFiles.contains(where: { $0.contains("Library/Themes/") && $0.lowercased().hasSuffix(".png") }) {
                                queueLogs.append("   [Snowboard] Detected IconBundles theme! Activate it in Settings -> Snowboard.")
                            }
                        }

                        installed[pkg.packageId] = InstalledRecord(
                            packageId: pkg.packageId,
                            name: pkg.name,
                            version: pkg.version,
                            section: pkg.section,
                            installedDate: Date(),
                            extractedFiles: res.extractedFiles,
                            isBuiltIn: false,
                            sourceURL: pkg.sourceURL
                        )
                        queueLogs.append("   [OK] Registered \(pkg.packageId) in dpkg status.json")
                    } catch {
                        queueLogs.append("   [ERR] \(error.localizedDescription)")
                    }
                }

            case .remove(let rec):
                queueLogs.append("-> Removing \(rec.name) (\(rec.version))...")
                try? await Task.sleep(nanoseconds: 220_000_000)
                if !rec.extractedFiles.isEmpty {
                    ContainerManager.shared.removeExtractedFiles(rec.extractedFiles)
                    queueLogs.append("   Removed \(rec.extractedFiles.count) extracted file(s) from /var/jb/")
                }
                DarwinFS.shared.removeTweakArtifacts(packageId: rec.packageId)
                installed.removeValue(forKey: rec.packageId)
                queueLogs.append("   [OK] Uninstalled \(rec.name) (cleaned /var/jb & dpkg/status)")
            }

            queueProgress = Double(index + 1) / total
        }

        springBoard.syncAfterPackageChange(installed)
        queueLogs.append("$ Done! Tap 'Restart SpringBoard' to apply changes.")
        queue.removeAll()
        isProcessingQueue = false
        queueDone = true
    }

    // MARK: - Built-in SpringBox Repo Catalog (10 Tweaks + 4 Themes)
    static func makeBuiltInPackages() -> [APTPackage] {
        let tweaks: [(id: String, name: String, ver: String, author: String, section: String, desc: String, icon: String, hex: String, kind: BuiltInPackageKind)] = [
            ("com.springbox.tweak.cylinder", "Cylinder Reborn", "1.2.0", "Reed Weichler & SpringBox", "Tweaks",
             "Make your Home Screen icons dance with 3D page-scroll animations: Cube Outside, Cube Inside, Spin, Wheel, Page Fade, Hinge, and Vortex.",
             "cube.transparent.fill", "2CB1BC", .tweak("cylinder")),

            ("com.springbox.tweak.fiveicondock", "FiveIconDock", "1.4.0", "SpringBox Team", "Tweaks",
             "Expand your Virtual SpringBoard Dock to hold 4, 5, or 6 app icons with clean automatic spacing.",
             "dock.rectangle", "3B82F6", .tweak("fiveicondock")),

            ("com.springbox.tweak.floatingdock", "FloatingDockPlus", "2.0.1", "SpringBox Team", "Tweaks",
             "Transforms the SpringBoard dock into an iPad-style floating glass pill with elevated shadow.",
             "rectangle.roundedbottom.fill", "6366F1", .tweak("floatingdock")),

            ("com.springbox.tweak.snowboard", "Snowboard", "1.5.4", "SparkDev & SpringBox", "Tweaks",
             "Lightweight icon theming engine for Virtual SpringBoard. Supports built-in themes AND real .deb IconBundles PNG themes!",
             "paintbrush.pointed.fill", "EC4899", .tweak("snowboard")),

            ("com.springbox.tweak.colorbadges", "ColorBadges", "1.5.0", "David Goldman & SpringBox", "Tweaks",
             "Colorize notification badges automatically to match each app icon or pick custom neon & teal palettes.",
             "app.badge.fill", "F43F5E", .tweak("colorbadges")),

            ("com.springbox.tweak.zeppelin", "Zeppelin", "2.1.0", "Alex Zielenski & SpringBox", "Tweaks",
             "Replace the carrier name in the custom Status Bar with any custom text, symbol, or emoji.",
             "antenna.radiowaves.left.and.right", "0EA5E9", .tweak("zeppelin")),

            ("com.springbox.tweak.prysm", "Prysm / GlassCC", "1.9.2", "LaughingQuoll & SpringBox", "Tweaks",
             "Bottom-anchored frosted glass Control Center with customizable accent tint and translucency.",
             "switch.2", "14B8A6", .tweak("prysm")),

            ("com.springbox.tweak.jellyfish", "Jellyfish", "1.6.4", "Justin Proulx & SpringBox", "Tweaks",
             "Modernized Lock Screen clock styles (Jellyfish Left, Kalm Minimal, Neon Glow) with custom colors.",
             "clock.badge.checkmark.fill", "8B5CF6", .tweak("jellyfish")),

            ("com.springbox.tweak.atria", "Atria Layout", "1.4.2", "ren7995 & SpringBox", "Tweaks",
             "Full Home Screen layout customization: adjust grid columns (3–5), icon scale, and squircle corner radius live.",
             "square.grid.3x3.fill", "F59E0B", .tweak("atria")),

            ("com.springbox.tweak.nolabels", "NoLabels", "1.0.3", "SpringBox Team", "Tweaks",
             "Hide Home Screen app icon labels for a clean, minimalist desktop aesthetic.",
             "text.badge.minus", "64748B", .tweak("nolabels")),

            // 4 Built-in Snowboard Icon Themes
            ("com.springbox.theme.ios6", "Classic iOS 6", "1.0.0", "SpringBox Design", "Themes",
             "Nostalgic glossy skeuomorphic icons with curved specular highlights and bevel borders.",
             "sparkles.rectangle.stack.fill", "0284C7", .theme("ios6")),

            ("com.springbox.theme.neon", "Neon Dark", "1.1.0", "SpringBox Design", "Themes",
             "Deep obsidian app icons with luminous neon outlines and glowing symbols.",
             "bolt.shield.fill", "D946EF", .theme("neon")),

            ("com.springbox.theme.pastel", "Pastel Minimal", "1.0.2", "SpringBox Design", "Themes",
             "Soft matte pastel icon surfaces for a calm, clean Home Screen.",
             "paintpalette.fill", "FB7185", .theme("pastel")),

            ("com.springbox.theme.monochrome", "Monochrome Glass", "1.0.5", "SpringBox Design", "Themes",
             "Frosted crystal monochrome icons that blend seamlessly with any wallpaper.",
             "circle.lefthalf.filled", "94A3B8", .theme("monochrome")),
        ]

        return tweaks.map { t in
            APTPackage(
                packageId: t.id,
                name: t.name,
                version: t.ver,
                author: t.author,
                maintainer: "SpringBox",
                section: t.section,
                description: t.desc,
                iconURL: nil,
                filename: nil,
                size: 48_200,
                depends: "firmware (>= 17.0)",
                architecture: "iphoneos-arm64",
                sourceURL: "springbox://builtin",
                sourceName: "SpringBox Official",
                isBuiltIn: true,
                builtInKind: t.kind,
                iconSystemName: t.icon,
                accentHex: t.hex
            )
        }
    }
}
