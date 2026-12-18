import SwiftUI
import UIKit

struct AppIconView: View {
    @EnvironmentObject var sb: SpringBoardState
    let item: AppIconItem
    var showLabel: Bool = true
    var size: CGFloat = 62

    @State private var wiggleToggle = false

    private var effectiveCornerRadius: CGFloat {
        if sb.isTweakInstalled("com.springbox.tweak.atria") && sb.settings.atriaEnabled {
            return CGFloat(sb.settings.iconCornerRadius)
        }
        return size * 0.23
    }

    private var effectiveScale: CGFloat {
        if sb.isTweakInstalled("com.springbox.tweak.atria") && sb.settings.atriaEnabled {
            return CGFloat(sb.settings.iconScale)
        }
        return 1.0
    }

    private var shouldHideLabel: Bool {
        !showLabel || (sb.isTweakInstalled("com.springbox.tweak.nolabels") && sb.settings.noLabelsEnabled)
    }

    private var badgeColor: Color {
        if sb.isTweakInstalled("com.springbox.tweak.colorbadges") && sb.settings.colorBadgesEnabled {
            switch sb.settings.badgeColorMode {
            case .classicRed: return .red
            case .matchIcon: return Color(hex: item.colorHex)
            case .neonCyan: return Color(hex: "06B6D4")
            case .mintTeal: return Color(hex: "2CB1BC")
            case .electricPurple: return Color(hex: "A855F7")
            }
        }
        return .red
    }

    var body: some View {
        let theme = sb.activeTheme
        VStack(spacing: 5) {
            ZStack(alignment: .topTrailing) {
                iconSurface(theme: theme)
                    .frame(width: size, height: size)
                    .clipShape(RoundedRectangle(cornerRadius: effectiveCornerRadius, style: .continuous))
                    .shadow(color: iconShadowColor(theme: theme), radius: theme.id == "neon" ? 10 : 5, y: 3)

                // Notification Badge
                if item.badgeCount > 0 && !sb.isJiggling {
                    Text("\(item.badgeCount)")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 6)
                        .frame(minWidth: 21, minHeight: 21)
                        .background(badgeColor)
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(Color.white.opacity(0.35), lineWidth: 1))
                        .offset(x: 6, y: -6)
                }

                // Jiggle mode delete (-) button
                if sb.isJiggling {
                    Button {
                        sb.hideApp(item)
                    } label: {
                        Image(systemName: "minus")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(.black.opacity(0.75))
                            .frame(width: 22, height: 22)
                            .background(.ultraThinMaterial)
                            .background(Color.white.opacity(0.75))
                            .clipShape(Circle())
                    }
                    .offset(x: -size + 14, y: -6)
                }
            }
            .scaleEffect(effectiveScale)

            if !shouldHideLabel {
                Text(item.name)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .shadow(color: .black.opacity(0.65), radius: 2, y: 1)
            }
        }
        .rotationEffect(.degrees(sb.isJiggling ? (wiggleToggle ? 2.2 : -2.2) : 0))
        .animation(
            sb.isJiggling
                ? .easeInOut(duration: 0.13).repeatForever(autoreverses: true)
                : .default,
            value: wiggleToggle
        )
        .onChange(of: sb.isJiggling) { _, newVal in
            wiggleToggle = newVal
        }
        .onAppear {
            if sb.isJiggling { wiggleToggle = true }
        }
        .onTapGesture {
            if sb.isJiggling {
                sb.moveApp(item, offset: 1)
            } else {
                sb.launch(item)
            }
        }
        .onLongPressGesture(minimumDuration: 0.45) {
            let gen = UIImpactFeedbackGenerator(style: .medium)
            gen.impactOccurred()
            withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                sb.isJiggling = true
            }
        }
    }

    private func iconShadowColor(theme: SnowboardTheme) -> Color {
        if theme.id == "neon" {
            return Color(hex: item.colorHex).opacity(0.65)
        }
        return .black.opacity(0.32)
    }

    @ViewBuilder
    private func iconSurface(theme: SnowboardTheme) -> some View {
        // 1. Check real .deb Snowboard IconBundles PNG match
        if !theme.isBuiltIn,
           let pngPath = theme.iconMap[item.bundleId.lowercased()],
           let uiImg = UIImage(contentsOfFile: pngPath) {
            Image(uiImage: uiImg)
                .resizable()
                .scaledToFill()
        } else {
            // 2. Built-in Snowboard theme renderers
            switch theme.id {
            case "ios6":
                ZStack {
                    LinearGradient(
                        colors: [Color(hex: item.colorHex), Color(hex: item.secondaryColorHex)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    // Classic glossy top dome
                    VStack(spacing: 0) {
                        Ellipse()
                            .fill(
                                LinearGradient(
                                    colors: [Color.white.opacity(0.62), Color.white.opacity(0.12)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                            .frame(width: size * 1.35, height: size * 0.65)
                            .offset(y: -size * 0.14)
                        Spacer()
                    }
                    Image(systemName: item.systemImage)
                        .font(.system(size: size * 0.44, weight: .semibold))
                        .foregroundColor(.white)
                        .shadow(color: .black.opacity(0.45), radius: 2, y: 2)
                }
                .overlay(
                    RoundedRectangle(cornerRadius: effectiveCornerRadius, style: .continuous)
                        .stroke(Color.white.opacity(0.45), lineWidth: 1.5)
                )

            case "neon":
                ZStack {
                    Color(hex: "09090F")
                    RadialGradient(
                        colors: [Color(hex: item.colorHex).opacity(0.35), .clear],
                        center: .center,
                        startRadius: 2,
                        endRadius: size * 0.6
                    )
                    Image(systemName: item.systemImage)
                        .font(.system(size: size * 0.44, weight: .semibold))
                        .foregroundColor(Color(hex: item.colorHex))
                        .shadow(color: Color(hex: item.colorHex), radius: 6)
                }
                .overlay(
                    RoundedRectangle(cornerRadius: effectiveCornerRadius, style: .continuous)
                        .stroke(
                            LinearGradient(
                                colors: [Color(hex: item.colorHex), Color(hex: item.secondaryColorHex)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 2
                        )
                )

            case "pastel":
                ZStack {
                    Color(hex: item.colorHex).opacity(0.28)
                        .background(Color.white.opacity(0.88))
                    Image(systemName: item.systemImage)
                        .font(.system(size: size * 0.42, weight: .medium))
                        .foregroundColor(Color(hex: item.colorHex))
                }

            case "monochrome":
                ZStack {
                    LinearGradient(
                        colors: [Color.white.opacity(0.30), Color.white.opacity(0.10)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    .background(.ultraThinMaterial)
                    Image(systemName: item.systemImage)
                        .font(.system(size: size * 0.42, weight: .light))
                        .foregroundColor(.white)
                }
                .overlay(
                    RoundedRectangle(cornerRadius: effectiveCornerRadius, style: .continuous)
                        .stroke(Color.white.opacity(0.35), lineWidth: 1)
                )

            default:
                ZStack {
                    LinearGradient(
                        colors: [Color(hex: item.colorHex), Color(hex: item.secondaryColorHex)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    Image(systemName: item.systemImage)
                        .font(.system(size: size * 0.44, weight: .semibold))
                        .foregroundColor(.white)
                        .shadow(color: .black.opacity(0.22), radius: 2, y: 1)
                }
            }
        }
    }
}
