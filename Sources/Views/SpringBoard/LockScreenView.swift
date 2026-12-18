import SwiftUI
import AVFoundation

struct LockScreenView: View {
    @EnvironmentObject var sb: SpringBoardState
    @State private var dragOffset: CGFloat = 0
    @State private var torchOn: Bool = false

    private var clockStyle: LockClockStyle {
        if sb.isTweakInstalled("com.springbox.tweak.jellyfish") && sb.settings.jellyfishEnabled {
            return sb.settings.lockClockStyle
        }
        return .iosDefault
    }

    private var clockColor: Color {
        if sb.isTweakInstalled("com.springbox.tweak.jellyfish") && sb.settings.jellyfishEnabled {
            return Color(hex: sb.settings.lockClockColorHex)
        }
        return .white
    }

    var body: some View {
        ZStack {
            WallpaperView()
                .overlay(Color.black.opacity(0.18))

            VStack(spacing: 0) {
                StatusBarView(onTapLeft: {}, onTapRight: {})
                    .padding(.top, 44)

                // Lock icon + Clock
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    VStack(alignment: clockStyle == .jellyfish ? .leading : .center, spacing: 6) {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(.white.opacity(0.85))
                            .padding(.bottom, 4)

                        Text(formatDate(ctx.date))
                            .font(.system(size: clockStyle == .kalm ? 16 : 19, weight: .semibold, design: .rounded))
                            .foregroundColor(clockColor.opacity(0.92))

                        Text(formatTime(ctx.date))
                            .font(clockFont)
                            .monospacedDigit()
                            .foregroundColor(clockColor)
                            .shadow(
                                color: (sb.settings.lockClockGlow && clockStyle != .iosDefault)
                                    ? clockColor.opacity(0.75)
                                    : .black.opacity(0.35),
                                radius: clockStyle == .neon ? 18 : 6
                            )
                    }
                    .frame(maxWidth: .infinity, alignment: clockStyle == .jellyfish ? .leading : .center)
                    .padding(.horizontal, 30)
                    .padding(.top, 36)
                }

                // Sample SpringBox Notification Pill
                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color(hex: "2CB1BC"))
                            .frame(width: 38, height: 38)
                        Image(systemName: "shippingbox.fill")
                            .foregroundColor(.white)
                            .font(.system(size: 18))
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text("Sileo")
                                .font(.system(size: 14, weight: .semibold))
                            Spacer()
                            Text("now")
                                .font(.system(size: 12))
                                .opacity(0.7)
                        }
                        Text("\(sb.installedPackages.count) packages active in /var/jb container")
                            .font(.system(size: 13))
                            .opacity(0.85)
                    }
                }
                .foregroundColor(.white)
                .padding(14)
                .background(.ultraThinMaterial)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .padding(.horizontal, 20)
                .padding(.top, 32)

                Spacer()

                // Quick action buttons (Flashlight & Camera)
                HStack {
                    Button {
                        toggleTorch()
                    } label: {
                        Image(systemName: torchOn ? "flashlight.on.fill" : "flashlight.off.fill")
                            .font(.system(size: 20, weight: .medium))
                            .foregroundColor(torchOn ? .black : .white)
                            .frame(width: 52, height: 52)
                            .background(torchOn ? Color.white : Color.black.opacity(0.35))
                            .background(.ultraThinMaterial)
                            .clipShape(Circle())
                    }

                    Spacer()

                    Button {
                        withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
                            sb.isLocked = false
                        }
                    } label: {
                        Image(systemName: "camera.fill")
                            .font(.system(size: 20, weight: .medium))
                            .foregroundColor(.white)
                            .frame(width: 52, height: 52)
                            .background(Color.black.opacity(0.35))
                            .background(.ultraThinMaterial)
                            .clipShape(Circle())
                    }
                }
                .padding(.horizontal, 44)
                .padding(.bottom, 18)

                // Swipe up hint + home bar
                VStack(spacing: 8) {
                    Text("Swipe up to unlock")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.white.opacity(0.8))
                    Capsule()
                        .fill(Color.white.opacity(0.85))
                        .frame(width: 136, height: 5)
                }
                .padding(.bottom, 14)
            }
        }
        .offset(y: min(0, dragOffset))
        .opacity(max(0.2, 1.0 + Double(dragOffset) / 420.0))
        .gesture(
            DragGesture()
                .onChanged { val in
                    if val.translation.height < 0 {
                        dragOffset = val.translation.height
                    }
                }
                .onEnded { val in
                    if val.translation.height < -110 {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                            sb.isLocked = false
                            dragOffset = 0
                        }
                    } else {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                            dragOffset = 0
                        }
                    }
                }
        )
        .ignoresSafeArea()
    }

    private var clockFont: Font {
        switch clockStyle {
        case .iosDefault: return .system(size: 82, weight: .bold, design: .rounded)
        case .jellyfish: return .system(size: 76, weight: .heavy, design: .default)
        case .kalm: return .system(size: 68, weight: .thin, design: .rounded)
        case .neon: return .system(size: 80, weight: .black, design: .monospaced)
        }
    }

    private func formatTime(_ d: Date) -> String {
        let df = DateFormatter()
        df.dateFormat = "h:mm"
        return df.string(from: d)
    }

    private func formatDate(_ d: Date) -> String {
        let df = DateFormatter()
        df.dateFormat = "EEEE, MMMM d"
        return df.string(from: d)
    }

    private func toggleTorch() {
        guard let device = AVCaptureDevice.default(for: .video), device.hasTorch else {
            torchOn.toggle()
            return
        }
        try? device.lockForConfiguration()
        if torchOn {
            device.torchMode = .off
            torchOn = false
        } else {
            try? device.setTorchModeOn(level: 0.7)
            torchOn = true
        }
        device.unlockForConfiguration()
    }
}
