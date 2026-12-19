import SwiftUI

struct WallpaperView: View {
    @EnvironmentObject var sb: SpringBoardState

    var body: some View {
        ZStack {
            if sb.settings.useCustomWallpaper, let img = sb.customWallpaperImage {
                Image(uiImage: img)
                    .resizable()
                    .scaledToFill()
                    .ignoresSafeArea()
            } else if sb.settings.wallpaperId == "sequoia" {
                iosDefaultWallpaper
            } else {
                let preset = WallpaperPreset.all.first(where: { $0.id == sb.settings.wallpaperId }) ?? WallpaperPreset.all[0]
                proceduralWallpaper(preset)
            }
        }
        .ignoresSafeArea()
    }

    /// Deep blue / indigo iOS-style default wallpaper.
    private var iosDefaultWallpaper: some View {
        ZStack {
            LinearGradient(
                colors: [Color(hex: "0B1B4B"), Color(hex: "16357A"), Color(hex: "2B1E6B"), Color(hex: "0A0F2E")],
                startPoint: .top,
                endPoint: .bottom
            )
            Ellipse()
                .fill(Color(hex: "3E7BFA").opacity(0.55))
                .frame(width: 520, height: 360)
                .blur(radius: 90)
                .rotationEffect(.degrees(-28))
                .offset(x: -60, y: -180)
            Ellipse()
                .fill(Color(hex: "7A5CFF").opacity(0.42))
                .frame(width: 460, height: 320)
                .blur(radius: 100)
                .rotationEffect(.degrees(24))
                .offset(x: 120, y: 120)
            Ellipse()
                .fill(Color(hex: "1FB6D6").opacity(0.28))
                .frame(width: 380, height: 260)
                .blur(radius: 90)
                .offset(x: -140, y: 300)
            LinearGradient(
                colors: [Color.white.opacity(0.06), Color.clear, Color.black.opacity(0.18)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }

    @ViewBuilder
    private func proceduralWallpaper(_ preset: WallpaperPreset) -> some View {
        let cols = preset.colors.map { Color(hex: $0) }
        ZStack {
            LinearGradient(
                colors: [cols[0], cols[1], cols[4]],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            RadialGradient(
                colors: [cols[2].opacity(0.85), .clear],
                center: .topTrailing,
                startRadius: 20,
                endRadius: 420
            )

            RadialGradient(
                colors: [cols[3].opacity(0.75), .clear],
                center: UnitPoint(x: 0.2, y: 0.72),
                startRadius: 10,
                endRadius: 360
            )
        }
    }
}
