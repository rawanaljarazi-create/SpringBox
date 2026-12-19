import SwiftUI
import UIKit

/// Renders crisp @3x iOS-style icon artwork for the real Apple SBIconView.
enum IconArtworkRenderer {
    static func renderIcon(
        item: AppIconItem,
        size: CGFloat,
        themeId: String,
        snowboardEnabled: Bool,
        availableThemes: [SnowboardTheme]
    ) -> UIImage {
        if let customRel = item.customIconPath {
            let iconURL = DarwinFS.shared.url(forVirtualPath: customRel)
            if let img = UIImage(contentsOfFile: iconURL.path) {
                return img
            }
        }

        if snowboardEnabled,
           let theme = availableThemes.first(where: { $0.id == themeId }),
           !theme.isBuiltIn {
            let key = item.bundleId.lowercased()
            if let path = theme.iconMap[key], let img = UIImage(contentsOfFile: path) {
                return img
            }
        }

        let activeTheme = snowboardEnabled ? themeId : "default"
        let format = UIGraphicsImageRendererFormat()
        format.scale = 3
        format.opaque = false
        let renderSize = CGSize(width: size, height: size)
        let renderer = UIGraphicsImageRenderer(size: renderSize, format: format)
        return renderer.image { ctx in
            let cg = ctx.cgContext
            let rect = CGRect(origin: .zero, size: renderSize)

            if activeTheme == "default" {
                drawAuthenticIcon(item: item, size: size, cg: cg, rect: rect)
                return
            }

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
            case "monochrome":
                topColor = UIColor(white: 0.90, alpha: 0.95)
                botColor = UIColor(white: 0.65, alpha: 0.95)
                symbolTint = UIColor(white: 0.14, alpha: 1.0)
            default:
                topColor = c1
                botColor = c2
            }
            fillGradient(cg, rect, topColor, botColor)
            if activeTheme == "ios6" {
                let gloss = UIBezierPath(ovalIn: CGRect(x: -size * 0.2, y: -size * 0.45, width: size * 1.4, height: size * 0.95))
                UIColor.white.withAlphaComponent(0.28).setFill()
                gloss.fill()
            }
            if activeTheme == "neon" {
                let path = UIBezierPath(roundedRect: rect.insetBy(dx: 2, dy: 2), cornerRadius: size * 0.22)
                c1.withAlphaComponent(0.85).setStroke()
                path.lineWidth = 2
                path.stroke()
            }
            drawSymbol(item.systemImage, size: size, tint: symbolTint, pointScale: 0.46)
        }
    }

    // MARK: - Authentic iOS artwork

    private static func drawAuthenticIcon(item: AppIconItem, size: CGFloat, cg: CGContext, rect: CGRect) {
        let id = item.id
        let bundle = item.bundleId.lowercased()

        func gradient(_ a: String, _ b: String) {
            fillGradient(cg, rect, UIColor(Color(hex: a)), UIColor(Color(hex: b)))
        }

        if id == "sileo" || id == "sileo-page2" {
            gradient("39C6CF", "149AA6")
            drawSymbol("shippingbox.fill", size: size, tint: .white, pointScale: 0.50)
        } else if id == "filza" || id == "filza-page2" {
            gradient("4DA3FF", "1F6FE0")
            drawSymbol("folder.fill", size: size, tint: .white, pointScale: 0.52)
        } else if id == "settings" || id == "prefs-p3" || id == "ios-settings" {
            gradient("D8D8DE", "8E8E96")
            drawGear(size: size, cg: cg)
        } else if id == "terminal" || id == "terminal-page2" {
            gradient("2A2A2E", "050506")
            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.monospacedSystemFont(ofSize: size * 0.34, weight: .bold),
                .foregroundColor: UIColor.white,
            ]
            let text = ">_" as NSString
            let ts = text.size(withAttributes: attrs)
            text.draw(at: CGPoint(x: size * 0.16, y: (size - ts.height) / 2), withAttributes: attrs)
        } else if id == "real-sb" {
            gradient("3A3A44", "141418")
            drawSpringBoardGlyph(size: size, cg: cg)
        } else if bundle.contains("mobilesafari") {
            drawSafari(size: size, cg: cg, rect: rect)
        } else if bundle.contains("mobilenotes") {
            drawNotes(size: size, cg: cg, rect: rect)
        } else if bundle.contains("calculator") {
            drawCalculator(size: size, cg: cg)
        } else if bundle.contains("mobilesms") {
            gradient("5BF675", "0CBD2A")
            drawMessageBubble(size: size)
        } else if bundle.contains("mobilephone") {
            gradient("5BF675", "0CBD2A")
            drawSymbol("phone.fill", size: size, tint: .white, pointScale: 0.50)
        } else if bundle.contains("mobilemail") {
            gradient("3AA0FF", "0A64D8")
            drawEnvelope(size: size)
        } else if bundle.contains("mobilecal") {
            drawCalendar(size: size, rect: rect)
        } else if bundle.contains("mobileslideshow") {
            drawPhotos(size: size, rect: rect)
        } else if bundle.contains("camera") {
            gradient("E6E6EA", "9A9AA2")
            drawCamera(size: size, cg: cg)
        } else if bundle.contains("music") {
            gradient("FB5C74", "FA2D55")
            drawSymbol("music.note", size: size, tint: .white, pointScale: 0.50)
        } else if bundle.contains("maps") {
            drawMaps(size: size, cg: cg, rect: rect)
        } else if bundle.contains("youtube") {
            UIColor.white.setFill()
            cg.fill(rect)
            drawSymbol("play.rectangle.fill", size: size, tint: UIColor(Color(hex: "FF0000")), pointScale: 0.62)
        } else {
            let c1 = UIColor(Color(hex: item.colorHex))
            let c2 = UIColor(Color(hex: item.secondaryColorHex))
            fillGradient(cg, rect, c1, c2)
            // subtle top gloss like iOS icons
            let gloss = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                   colors: [UIColor.white.withAlphaComponent(0.18).cgColor, UIColor.clear.cgColor] as CFArray,
                                   locations: [0, 1])!
            cg.drawLinearGradient(gloss, start: .zero, end: CGPoint(x: 0, y: size * 0.55), options: [])
            drawSymbol(item.systemImage, size: size, tint: .white, pointScale: 0.50)
        }
    }

    private static func fillGradient(_ cg: CGContext, _ rect: CGRect, _ top: UIColor, _ bottom: UIColor) {
        guard let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [top.cgColor, bottom.cgColor] as CFArray, locations: [0, 1]) else {
            top.setFill(); cg.fill(rect); return
        }
        cg.saveGState()
        cg.clip(to: rect)
        cg.drawLinearGradient(g, start: CGPoint(x: rect.midX, y: rect.minY), end: CGPoint(x: rect.midX, y: rect.maxY), options: [])
        cg.restoreGState()
    }

    private static func drawSymbol(_ name: String, size: CGFloat, tint: UIColor, pointScale: CGFloat) {
        let cfg = UIImage.SymbolConfiguration(pointSize: size * pointScale, weight: .semibold)
        guard let sym = UIImage(systemName: name, withConfiguration: cfg)?.withTintColor(tint, renderingMode: .alwaysOriginal) else { return }
        let s = sym.size
        sym.draw(in: CGRect(x: (size - s.width) / 2, y: (size - s.height) / 2, width: s.width, height: s.height))
    }

    private static func drawMessageBubble(size: CGFloat) {
        let w = size * 0.62, h = size * 0.50
        let r = CGRect(x: (size - w) / 2, y: size * 0.22, width: w, height: h)
        let p = UIBezierPath(roundedRect: r, cornerRadius: h * 0.48)
        let tail = UIBezierPath()
        tail.move(to: CGPoint(x: r.minX + w * 0.18, y: r.maxY - h * 0.12))
        tail.addQuadCurve(to: CGPoint(x: r.minX + w * 0.06, y: r.maxY + h * 0.20), controlPoint: CGPoint(x: r.minX + w * 0.17, y: r.maxY + h * 0.10))
        tail.addQuadCurve(to: CGPoint(x: r.minX + w * 0.36, y: r.maxY - h * 0.02), controlPoint: CGPoint(x: r.minX + w * 0.26, y: r.maxY + h * 0.12))
        UIColor.white.setFill()
        p.fill()
        tail.fill()
    }

    private static func drawEnvelope(size: CGFloat) {
        let w = size * 0.66, h = size * 0.46
        let r = CGRect(x: (size - w) / 2, y: (size - h) / 2, width: w, height: h)
        UIColor.white.setFill()
        UIBezierPath(roundedRect: r, cornerRadius: size * 0.05).fill()
        let flap = UIBezierPath()
        flap.move(to: CGPoint(x: r.minX + 2, y: r.minY + 2))
        flap.addLine(to: CGPoint(x: r.midX, y: r.midY + h * 0.08))
        flap.addLine(to: CGPoint(x: r.maxX - 2, y: r.minY + 2))
        UIColor(Color(hex: "1E73E0")).setStroke()
        flap.lineWidth = size * 0.035
        flap.lineJoinStyle = .round
        flap.stroke()
    }

    private static func drawSafari(size: CGFloat, cg: CGContext, rect: CGRect) {
        fillGradient(cg, rect, UIColor(Color(hex: "F4F7FB")), UIColor(Color(hex: "DDE6F2")))
        let c = CGPoint(x: size / 2, y: size / 2)
        let radius = size * 0.40
        UIColor.white.setFill()
        UIBezierPath(ovalIn: CGRect(x: c.x - radius, y: c.y - radius, width: radius * 2, height: radius * 2)).fill()
        UIColor(Color(hex: "1E88F5")).setStroke()
        let ring = UIBezierPath(ovalIn: CGRect(x: c.x - radius, y: c.y - radius, width: radius * 2, height: radius * 2))
        ring.lineWidth = size * 0.025
        ring.stroke()
        for i in 0..<60 {
            let a = CGFloat(i) / 60 * .pi * 2
            let long = i % 5 == 0
            let r1 = radius * (long ? 0.80 : 0.88)
            let r2 = radius * 0.95
            let tick = UIBezierPath()
            tick.move(to: CGPoint(x: c.x + cos(a) * r1, y: c.y + sin(a) * r1))
            tick.addLine(to: CGPoint(x: c.x + cos(a) * r2, y: c.y + sin(a) * r2))
            UIColor(Color(hex: "1E88F5")).withAlphaComponent(long ? 0.9 : 0.45).setStroke()
            tick.lineWidth = size * (long ? 0.018 : 0.010)
            tick.stroke()
        }
        let d = CGFloat.pi / 4
        let tip1 = CGPoint(x: c.x + cos(-d) * radius * 0.70, y: c.y + sin(-d) * radius * 0.70)
        let tip2 = CGPoint(x: c.x - cos(-d) * radius * 0.70, y: c.y - sin(-d) * radius * 0.70)
        let side1 = CGPoint(x: c.x + cos(-d + .pi / 2) * radius * 0.16, y: c.y + sin(-d + .pi / 2) * radius * 0.16)
        let side2 = CGPoint(x: c.x - cos(-d + .pi / 2) * radius * 0.16, y: c.y - sin(-d + .pi / 2) * radius * 0.16)
        let red = UIBezierPath()
        red.move(to: tip1); red.addLine(to: side1); red.addLine(to: side2); red.close()
        UIColor(Color(hex: "FF3B30")).setFill()
        red.fill()
        let white = UIBezierPath()
        white.move(to: tip2); white.addLine(to: side1); white.addLine(to: side2); white.close()
        UIColor(Color(hex: "C7CDD6")).setFill()
        white.fill()
    }

    private static func drawNotes(size: CGFloat, cg: CGContext, rect: CGRect) {
        UIColor(Color(hex: "FCFCFC")).setFill()
        cg.fill(rect)
        UIColor(Color(hex: "F7CE46")).setFill()
        cg.fill(CGRect(x: 0, y: 0, width: size, height: size * 0.24))
        UIColor(Color(hex: "D9B53A")).setFill()
        cg.fill(CGRect(x: 0, y: size * 0.225, width: size, height: size * 0.015))
        UIColor(Color(hex: "D1D1D6")).setFill()
        for i in 0..<4 {
            let y = size * (0.40 + CGFloat(i) * 0.14)
            cg.fill(CGRect(x: size * 0.12, y: y, width: size * 0.76, height: size * 0.018))
        }
    }

    private static func drawCalendar(size: CGFloat, rect: CGRect) {
        UIColor.white.setFill()
        UIRectFill(rect)
        let df = DateFormatter()
        df.dateFormat = "EEE"
        let weekday = df.string(from: Date()).uppercased()
        let day = Calendar.current.component(.day, from: Date())
        let wAttrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: size * 0.17, weight: .semibold),
            .foregroundColor: UIColor(Color(hex: "FF3B30")),
        ]
        let w = weekday as NSString
        let ws = w.size(withAttributes: wAttrs)
        w.draw(at: CGPoint(x: (size - ws.width) / 2, y: size * 0.08), withAttributes: wAttrs)
        let dAttrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: size * 0.52, weight: .light),
            .foregroundColor: UIColor.black,
        ]
        let d = "\(day)" as NSString
        let ds = d.size(withAttributes: dAttrs)
        d.draw(at: CGPoint(x: (size - ds.width) / 2, y: size * 0.30), withAttributes: dAttrs)
    }

    private static func drawPhotos(size: CGFloat, rect: CGRect) {
        UIColor.white.setFill()
        UIRectFill(rect)
        let colors = ["F9D423", "FC913A", "F9536B", "B74BD9", "5B8DEF", "3FC1C9", "5BD675", "B5D94B"]
        let c = CGPoint(x: size / 2, y: size / 2)
        for (i, hex) in colors.enumerated() {
            let a = CGFloat(i) / CGFloat(colors.count) * .pi * 2
            let pc = CGPoint(x: c.x + cos(a) * size * 0.17, y: c.y + sin(a) * size * 0.17)
            let pr = size * 0.15
            UIColor(Color(hex: hex)).withAlphaComponent(0.78).setFill()
            UIBezierPath(ovalIn: CGRect(x: pc.x - pr, y: pc.y - pr, width: pr * 2, height: pr * 2)).fill()
        }
    }

    private static func drawCalculator(size: CGFloat, cg: CGContext) {
        UIColor(Color(hex: "1C1C1E")).setFill()
        cg.fill(CGRect(x: 0, y: 0, width: size, height: size))
        let labels = ["", "±", "%", "÷", "7", "8", "9", "×", "4", "5", "6", "−", "1", "2", "3", "+", "", "0", "", "="]
        let cell = size / 4.6
        let originX = (size - cell * 4) / 2
        let originY = (size - cell * 5) / 2
        for row in 0..<5 {
            for col in 0..<4 {
                let idx = row * 4 + col
                let r = CGRect(x: originX + CGFloat(col) * cell + cell * 0.08, y: originY + CGFloat(row) * cell + cell * 0.08, width: cell * 0.84, height: cell * 0.84)
                let fill: UIColor = col == 3 ? UIColor(Color(hex: "FF9F0A")) : (row == 0 ? UIColor(Color(hex: "A5A5A5")) : UIColor(Color(hex: "333333")))
                fill.setFill()
                UIBezierPath(ovalIn: r).fill()
                let t = labels[idx] as NSString
                if t.length > 0 {
                    let attrs: [NSAttributedString.Key: Any] = [
                        .font: UIFont.systemFont(ofSize: cell * 0.46, weight: .medium),
                        .foregroundColor: row == 0 ? UIColor.black : UIColor.white,
                    ]
                    let ts = t.size(withAttributes: attrs)
                    t.draw(at: CGPoint(x: r.midX - ts.width / 2, y: r.midY - ts.height / 2), withAttributes: attrs)
                }
            }
        }
    }

    private static func drawGear(size: CGFloat, cg: CGContext) {
        let c = CGPoint(x: size / 2, y: size / 2)
        let outer = size * 0.34
        let teeth = 8
        let path = UIBezierPath()
        for i in 0..<(teeth * 2) {
            let a = CGFloat(i) / CGFloat(teeth * 2) * .pi * 2
            let r = i % 2 == 0 ? outer : outer * 0.80
            let p = CGPoint(x: c.x + cos(a) * r, y: c.y + sin(a) * r)
            if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
        }
        path.close()
        UIColor(Color(hex: "5C5C63")).setFill()
        path.fill()
        UIColor(Color(hex: "D0D0D6")).setFill()
        let hole = outer * 0.40
        UIBezierPath(ovalIn: CGRect(x: c.x - hole, y: c.y - hole, width: hole * 2, height: hole * 2)).fill()
        _ = cg
    }

    private static func drawCamera(size: CGFloat, cg: CGContext) {
        let body = CGRect(x: size * 0.16, y: size * 0.30, width: size * 0.68, height: size * 0.46)
        UIColor(Color(hex: "4A4A50")).setFill()
        UIBezierPath(roundedRect: body, cornerRadius: size * 0.08).fill()
        UIColor(Color(hex: "4A4A50")).setFill()
        UIBezierPath(roundedRect: CGRect(x: size * 0.36, y: size * 0.24, width: size * 0.28, height: size * 0.10), cornerRadius: size * 0.03).fill()
        let lr = size * 0.15
        UIColor(Color(hex: "1F2A38")).setFill()
        UIBezierPath(ovalIn: CGRect(x: size / 2 - lr, y: body.midY - lr, width: lr * 2, height: lr * 2)).fill()
        UIColor(Color(hex: "6FA8DC")).setFill()
        let inner = lr * 0.55
        UIBezierPath(ovalIn: CGRect(x: size / 2 - inner, y: body.midY - inner, width: inner * 2, height: inner * 2)).fill()
        _ = cg
    }

    private static func drawMaps(size: CGFloat, cg: CGContext, rect: CGRect) {
        UIColor(Color(hex: "E9E4D4")).setFill()
        cg.fill(rect)
        UIColor(Color(hex: "A9D8F5")).setFill()
        let water = UIBezierPath()
        water.move(to: CGPoint(x: 0, y: size * 0.70))
        water.addCurve(to: CGPoint(x: size, y: size * 0.55), controlPoint1: CGPoint(x: size * 0.3, y: size * 0.85), controlPoint2: CGPoint(x: size * 0.7, y: size * 0.40))
        water.addLine(to: CGPoint(x: size, y: size))
        water.addLine(to: CGPoint(x: 0, y: size))
        water.close()
        water.fill()
        UIColor(Color(hex: "BFE3A8")).setFill()
        UIBezierPath(ovalIn: CGRect(x: size * 0.05, y: size * 0.05, width: size * 0.40, height: size * 0.30)).fill()
        let road = UIBezierPath()
        road.move(to: CGPoint(x: size * 0.10, y: size))
        road.addLine(to: CGPoint(x: size * 0.55, y: 0))
        UIColor.white.setStroke()
        road.lineWidth = size * 0.09
        road.stroke()
        let road2 = UIBezierPath()
        road2.move(to: CGPoint(x: 0, y: size * 0.40))
        road2.addLine(to: CGPoint(x: size, y: size * 0.30))
        UIColor(Color(hex: "F7D774")).setStroke()
        road2.lineWidth = size * 0.06
        road2.stroke()
        drawSymbol("mappin", size: size, tint: UIColor(Color(hex: "FF3B30")), pointScale: 0.34)
    }

    private static func drawSpringBoardGlyph(size: CGFloat, cg: CGContext) {
        let colors = ["0A84FF", "30D158", "FF9F0A", "FF375F", "BF5AF2", "64D2FF", "FFD60A", "FF453A", "5E5CE6"]
        let gap = size * 0.06
        let cell = (size * 0.66 - gap * 2) / 3
        let origin = size * 0.17
        for i in 0..<9 {
            let r = CGFloat(i / 3), c = CGFloat(i % 3)
            let rect = CGRect(x: origin + c * (cell + gap), y: origin + r * (cell + gap), width: cell, height: cell)
            UIColor(Color(hex: colors[i])).setFill()
            UIBezierPath(roundedRect: rect, cornerRadius: cell * 0.26).fill()
        }
        _ = cg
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

/// Visual host for a real Apple SBIconView. Touch handling is intentionally disabled in UIKit;
/// SwiftUI owns taps so ScrollView paging keeps working.
struct RealSBIconViewRepresentable: UIViewRepresentable {
    let item: AppIconItem
    let size: CGFloat
    let showLabel: Bool
    let editing: Bool
    let cornerRadius: CGFloat
    let badgeText: String?
    let badgeColor: UIColor
    let image: UIImage

    func makeUIView(context: Context) -> UIView {
        let v = RealSpringBoardHost.makeHostedIconView(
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
            onTap: {},
            onLongPress: {},
            onHide: nil
        )
        v.isUserInteractionEnabled = false
        return v
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        uiView.isUserInteractionEnabled = false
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

/// Press-down darkening like real SpringBoard icons.
struct SpringBoardIconButtonStyle: ButtonStyle {
    let iconSize: CGFloat
    let cornerRadius: CGFloat
    let tileWidth: CGFloat

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .overlay(alignment: .top) {
                if configuration.isPressed {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(Color.black.opacity(0.28))
                        .frame(width: iconSize, height: iconSize)
                }
            }
            .animation(.easeOut(duration: 0.08), value: configuration.isPressed)
    }
}

/// One Home Screen / Dock icon: real SBIconView visuals + reliable SwiftUI tap, press and long-press.
struct RealSBIconTile: View {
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

    @State private var suppressNextTap = false

    private var tileWidth: CGFloat { max(size + 14, 68) }
    private var tileHeight: CGFloat { showLabel ? size + 20 : size }

    var body: some View {
        Button {
            if suppressNextTap {
                suppressNextTap = false
                return
            }
            onTap()
        } label: {
            RealSBIconViewRepresentable(
                item: item,
                size: size,
                showLabel: showLabel,
                editing: editing,
                cornerRadius: cornerRadius,
                badgeText: badgeText,
                badgeColor: badgeColor,
                image: image
            )
            .frame(width: tileWidth, height: tileHeight)
            .allowsHitTesting(false)
            .contentShape(Rectangle())
        }
        .buttonStyle(SpringBoardIconButtonStyle(iconSize: size, cornerRadius: cornerRadius, tileWidth: tileWidth))
        .simultaneousGesture(
            LongPressGesture(minimumDuration: 0.45)
                .onEnded { _ in
                    suppressNextTap = true
                    onLongPress()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { suppressNextTap = false }
                }
        )
        .overlay(alignment: .topLeading) {
            if editing, let onHide {
                Button(action: onHide) {
                    Image(systemName: "minus")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(.black.opacity(0.78))
                        .frame(width: 22, height: 22)
                        .background(Color.white.opacity(0.88))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .offset(x: (tileWidth - size) / 2 - 7, y: -7)
            }
        }
        .accessibilityLabel(item.name)
    }
}

/// Hosts a real Apple SBFloatingDockPlatterView with translucent frosted glass.
struct RealSBDockPlatterView: UIViewRepresentable {
    let cornerRadius: CGFloat
    let floatingStyle: Bool

    func makeUIView(context: Context) -> UIView {
        let v = RealSpringBoardHost.makeHostedDockPlatter(
            withCornerRadius: cornerRadius,
            floatingStyle: floatingStyle
        )
        v.isUserInteractionEnabled = false
        return v
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        uiView.isUserInteractionEnabled = false
        RealSpringBoardHost.updateHostedDockPlatter(
            uiView,
            cornerRadius: cornerRadius,
            floatingStyle: floatingStyle
        )
    }
}
