import SwiftUI

// MARK: - Color Hex Helper
extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch cleaned.count {
        case 3:
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6:
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8:
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (255, 44, 177, 188)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
            opacity: Double(a) / 255
        )
    }
}

// MARK: - Built-in Apps
enum BuiltInApp: String, Codable, CaseIterable, Identifiable {
    case sileo
    case filza
    case settings
    case terminal
    case calculator
    case notes
    case realSB

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .sileo: return "Sileo"
        case .filza: return "Filza"
        case .settings: return "Settings"
        case .terminal: return "Terminal"
        case .calculator: return "Calculator"
        case .notes: return "Notes"
        case .realSB: return "Real SB"
        }
    }
}

enum AppLaunchAction: Codable, Equatable {
    case builtIn(BuiltInApp)
    case urlScheme(String)
    case guestApp(String)
}

struct AppIconItem: Identifiable, Codable, Equatable {
    let id: String
    let bundleId: String
    var name: String
    var systemImage: String
    var colorHex: String
    var secondaryColorHex: String
    var action: AppLaunchAction
    var badgeCount: Int
    var page: Int
    var isDock: Bool
    var isHidden: Bool = false
    var customIconPath: String? = nil
}

// MARK: - Tweak Enums
enum CylinderEffect: String, Codable, CaseIterable, Identifiable {
    case none = "None"
    case cubeOutside = "Cube (Outside)"
    case cubeInside = "Cube (Inside)"
    case spin = "Spin"
    case wheel = "Wheel"
    case pageFade = "Page Fade"
    case hinge = "Hinge"
    case vortex = "Vortex"

    var id: String { rawValue }
}

enum BadgeColorMode: String, Codable, CaseIterable, Identifiable {
    case classicRed = "Classic Red"
    case matchIcon = "Match Icon"
    case neonCyan = "Neon Cyan"
    case mintTeal = "Sileo Teal"
    case electricPurple = "Electric Purple"

    var id: String { rawValue }
}

enum LockClockStyle: String, Codable, CaseIterable, Identifiable {
    case iosDefault = "Default iOS"
    case jellyfish = "Jellyfish (Left)"
    case kalm = "Kalm (Minimal)"
    case neon = "Neon Glow"

    var id: String { rawValue }
}

// MARK: - Tweak Settings
struct TweakSettings: Codable, Equatable {
    // Cylinder Reborn
    var cylinderEnabled: Bool = true
    var cylinderEffect: CylinderEffect = .cubeOutside

    // FiveIconDock & FloatingDockPlus
    var fiveIconDockEnabled: Bool = false
    var dockCount: Int = 4
    var floatingDockEnabled: Bool = false

    // Snowboard
    var snowboardEnabled: Bool = true
    var activeThemeId: String = "default"

    // ColorBadges
    var colorBadgesEnabled: Bool = false
    var badgeColorMode: BadgeColorMode = .matchIcon

    // Zeppelin
    var zeppelinEnabled: Bool = true
    var carrierText: String = "SpringBox 5G"

    // Prysm / GlassCC
    var prysmEnabled: Bool = false
    var ccTintHex: String = "2CB1BC"
    var ccGlassOpacity: Double = 0.78

    // Jellyfish LockScreen
    var jellyfishEnabled: Bool = true
    var lockClockStyle: LockClockStyle = .jellyfish
    var lockClockColorHex: String = "FFFFFF"
    var lockClockGlow: Bool = true

    // Atria Layout
    var atriaEnabled: Bool = false
    var gridColumns: Int = 4
    var iconScale: Double = 1.0
    var iconCornerRadius: Double = 16.0

    // NoLabels
    var noLabelsEnabled: Bool = false

    // Appearance & Wallpaper
    var wallpaperId: String = "sequoia"
    var useCustomWallpaper: Bool = false
    var darkModeEnabled: Bool = true
}

// MARK: - Snowboard Theme
struct SnowboardTheme: Identifiable, Equatable {
    let id: String
    let name: String
    let subtitle: String
    let isBuiltIn: Bool
    let bundlePath: String?
    /// Maps lowercase bundleId -> absolute PNG path on disk
    let iconMap: [String: String]
}

// MARK: - APT / Sileo Models
struct APTSource: Identifiable, Codable, Equatable {
    let id: String
    var name: String
    var url: String
    var suite: String
    var components: String
    var isBuiltIn: Bool
    var lastUpdated: Date?
    var packageCount: Int
    var iconSystemName: String
    var lastError: String?
}

enum BuiltInPackageKind: Codable, Equatable {
    case tweak(String)
    case theme(String)
}

struct APTPackage: Identifiable, Codable, Equatable {
    var id: String { packageId }
    let packageId: String
    let name: String
    let version: String
    let author: String
    let maintainer: String
    let section: String
    let description: String
    let iconURL: String?
    let filename: String?
    let size: Int64
    let depends: String?
    let architecture: String
    let sourceURL: String
    let sourceName: String
    let isBuiltIn: Bool
    let builtInKind: BuiltInPackageKind?
    let iconSystemName: String?
    let accentHex: String?
}

struct InstalledRecord: Identifiable, Codable, Equatable {
    var id: String { packageId }
    let packageId: String
    let name: String
    let version: String
    let section: String
    let installedDate: Date
    let extractedFiles: [String]
    let isBuiltIn: Bool
    let sourceURL: String
}

enum QueueAction: Identifiable, Equatable {
    case install(APTPackage)
    case remove(InstalledRecord)

    var id: String {
        switch self {
        case .install(let p): return "install:\(p.packageId)"
        case .remove(let r): return "remove:\(r.packageId)"
        }
    }

    var packageId: String {
        switch self {
        case .install(let p): return p.packageId
        case .remove(let r): return r.packageId
        }
    }

    var displayName: String {
        switch self {
        case .install(let p): return p.name
        case .remove(let r): return r.name
        }
    }
}

struct WallpaperPreset: Identifiable {
    let id: String
    let name: String
    let colors: [String]
    let accent: String
}

extension WallpaperPreset {
    static let all: [WallpaperPreset] = [
        WallpaperPreset(id: "sequoia", name: "Sequoia Dusk", colors: ["0F172A", "1E1B4B", "3B0764", "9D174D", "F97316"], accent: "F97316"),
        WallpaperPreset(id: "aurora", name: "Midnight Aurora", colors: ["042F2E", "0F766E", "134E4A", "1E3A8A", "020617"], accent: "2DD4BF"),
        WallpaperPreset(id: "miami", name: "Cyber Miami", colors: ["1A0B2E", "4C1D95", "DB2777", "06B6D4", "0F172A"], accent: "EC4899"),
        WallpaperPreset(id: "solar", name: "Solar Flare", colors: ["450A0A", "9A3412", "EA580C", "F59E0B", "1C1917"], accent: "FB923C"),
        WallpaperPreset(id: "ocean", name: "Deep Ocean", colors: ["020617", "0C4A6E", "0284C7", "22D3EE", "0F172A"], accent: "38BDF8"),
        WallpaperPreset(id: "emerald", name: "Emerald Glass", colors: ["052E16", "065F46", "10B981", "14B8A6", "022C22"], accent: "34D399"),
        WallpaperPreset(id: "obsidian", name: "Obsidian Minimal", colors: ["09090B", "18181B", "27272A", "18181B", "09090B"], accent: "A1A1AA"),
    ]
}
