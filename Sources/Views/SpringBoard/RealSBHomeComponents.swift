import SwiftUI
import UIKit

/// Renders crisp high-resolution UIImage artwork for real Apple SBIconView + SBBoxLeafIconDataSource,
/// supporting Snowboard built-in themes and real .deb IconBundles PNGs from /var/jb/Library/Themes/.
enum IconArtworkRenderer {
    static func renderIcon(
        item: AppIconItem,
        size: CGFloat,
        themeId: String,
        snowboardEnabled: Bool,
        availableThemes: [SnowboardTheme]
    ) -> UIImage {
        // 0. Guest .ipa app icon PNG straight from /var/jb/Applications/<App>.app/
        if let customRel = item.customIconPath {
            let iconURL = DarwinFS.shared.url(forVirtualPath: customRel)
            if let img = UIImage(contentsOfFile: iconURL.path) {
                return img
            }
        }

        // 1. Check real .deb Snowboard IconBundles PNG on disk
        if snowboardEnabled,
           let theme = availableThemes.first(where: { $0.id == themeId }),
           !theme.isBuiltIn {
            let key = item.bundleId.lowercased()
            if let path = theme.iconMap[key], let img = UIImage(contentsOfFile: path) {
                return img
            }
        }

        let activeTheme = snowboardEnabled ? themeId : "default"
        let renderSize = CGSize(width: size, height: size)
        let renderer = UIGraphicsImageRenderer(size: renderSize)
        return renderer.image { ctx in
            let rect = CGRect(origin: .zero, size: renderSize)
            let cgCtx = ctx.cgContext

            let c1 = UIColor(Color(hex: item.colorHex))
            let c2 = UIColor(Color(hex: item.secondaryColorHex))

            let topColor: UIColor
            let botColor: UIColor
            var symbolTint: UIColor = .white

            switch activeTheme {
            case "neon":
                topColor = UIColor(Color(hex: "0F111A"))
                botColor = UIColor(Color(hex: "1B1E2E"))
                symbolTint = c1
            case "pastel":
                topColor = c1.withAlphaComponent(0.65)
                botColor = c2.withAlphaComponent(0.45)
                symbolTint = .white
            case "monochrome":
                topColor = UIColor(white: 0.90, alpha: 0.95)
                botColor = UIColor(white: 0.65, alpha: 0.95)
                symbolTint = UIColor(white: 0.14, alpha: 1.0)
            default:
                topColor = c1
                botColor = c2
            }

            let colors = [topColor.cgColor, botColor.cgColor] as CFArray
            if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0.0, 1.0]) {
                cgCtx.drawLinearGradient(
                    grad,
                    start: CGPoint(x: 0, y: 0),
                    end: CGPoint(x: size, y: size),
                    options: []
                )
            } else {
                topColor.setFill()
                cgCtx.fill(rect)
            }

            // Classic iOS 6 glossy top arc shine
            if activeTheme == "ios6" {
                cgCtx.saveGState()
                let glossRect = CGRect(x: -size * 0.2, y: -size * 0.45, width: size * 1.4, height: size * 0.95)
                let glossPath = UIBezierPath(ovalIn: glossRect)
                UIColor.white.withAlphaComponent(0.28).setFill()
                glossPath.fill()
                cgCtx.restoreGState()
            }

            // Neon theme inner glow border
            if activeTheme == "neon" {
                cgCtx.saveGState()
                let inset = rect.insetBy(dx: 2.0, dy: 2.0)
                let path = UIBezierPath(roundedRect: inset, cornerRadius: size * 0.22)
                c1.withAlphaComponent(0.85).setStroke()
                path.lineWidth = 2.0
                path.stroke()
                cgCtx.restoreGState()
            }

            // Draw crisp SF Symbol
            let cfg = UIImage.SymbolConfiguration(pointSize: size * 0.44, weight: .semibold)
            if let sym = UIImage(systemName: item.systemImage, withConfiguration: cfg)?
                .withTintColor(symbolTint, renderingMode: .alwaysOriginal) {
                let symSize = sym.size
                let origin = CGPoint(
                    x: (size - symSize.width) / 2.0,
                    y: (size - symSize.height) / 2.0
                )
                sym.draw(in: CGRect(origin: origin, size: symSize))
            }
        }
    }

    static func badgeUIColor(item: AppIconItem, settings: TweakSettings, colorBadgesInstalled: Bool) -> UIColor {
        guard colorBadgesInstalled && settings.colorBadgesEnabled else {
            return .systemRed
        }
        switch settings.badgeColorMode {
        case .classicRed: return .systemRed
        case .matchIcon: return UIColor(Color(hex: item.colorHex))
        case .neonCyan: return UIColor(Color(hex: "00E5FF"))
        case .mintTeal: return UIColor(Color(hex: "2CB1BC"))
        case .electricPurple: return UIColor(Color(hex: "A855F7"))
        }
    }
}

/// Hosts a real Apple SpringBoardHome.framework SBIconView + SBLeafIcon + SBBoxLeafIconDataSource.
struct RealSBIconViewRepresentable: UIViewRepresentable {
    let item: AppIconItem
    let size: CGFloat
    let showLabel: Bool
    let editing: Bool
    let cornerRadius: CGFloat
    let badgeText: String?
    let badgeColor: UIColor
    let image: UIImage
    let onTap: () -> Void
    let onLongPress: () -> Void
    let onHide: (() -> Void)?

    func makeUIView(context: Context) -> UIView {
        RealSpringBoardHost.makeHostedIconView(
            withLeafId: item.id,
            bundleId: item.bundleId,
            displayName: item.name,
            image: image,
            iconSize: size,
            cornerRadius: cornerRadius,
            showLabel: showLabel,
            editing: editing,
            badgeText: badgeText,
            badgeColor: badgeColor,
            onTap: onTap,
            onLongPress: onLongPress,
            onHide: onHide
        )
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        RealSpringBoardHost.updateHostedIconView(
            uiView,
            displayName: item.name,
            image: image,
            iconSize: size,
            cornerRadius: cornerRadius,
            showLabel: showLabel,
            editing: editing,
            badgeText: badgeText,
            badgeColor: badgeColor
        )
    }
}

/// Hosts a real Apple SpringBoardHome.framework SBFloatingDockPlatterView with translucent frosted glass.
struct RealSBDockPlatterView: UIViewRepresentable {
    let cornerRadius: CGFloat
    let floatingStyle: Bool

    func makeUIView(context: Context) -> UIView {
        RealSpringBoardHost.makeHostedDockPlatter(
            withCornerRadius: cornerRadius,
            floatingStyle: floatingStyle
        )
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        RealSpringBoardHost.updateHostedDockPlatter(
            uiView,
            cornerRadius: cornerRadius,
            floatingStyle: floatingStyle
        )
    }
}
