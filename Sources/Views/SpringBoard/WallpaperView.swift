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
            } else {
                let preset = WallpaperPreset.all.first(where: { $0.id == sb.settings.wallpaperId }) ?? WallpaperPreset.all[0]
                proceduralWallpaper(preset)
            }
        }
        .ignoresSafeArea()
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

            Circle()
                .fill(Color(hex: preset.accent).opacity(0.32))
                .frame(width: 300, height: 300)
                .blur(radius: 70)
                .offset(x: 90, y: -140)

            Circle()
                .fill(cols[2].opacity(0.35))
                .frame(width: 280, height: 280)
                .blur(radius: 80)
                .offset(x: -110, y: 180)
        }
    }
}
