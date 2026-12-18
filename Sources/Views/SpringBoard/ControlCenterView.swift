import SwiftUI
import UIKit

struct ControlCenterView: View {
    @EnvironmentObject var sb: SpringBoardState

    @State private var wifiOn = true
    @State private var btOn = true
    @State private var airplaneOn = false
    @State private var airdropOn = true
    @State private var brightness: CGFloat = UIScreen.main.brightness
    @State private var volume: CGFloat = 0.65

    private var isPrysm: Bool {
        sb.isTweakInstalled("com.springbox.tweak.prysm") && sb.settings.prysmEnabled
    }

    private var tintColor: Color {
        isPrysm ? Color(hex: sb.settings.ccTintHex) : Color(hex: "2CB1BC")
    }

    private var moduleBG: Color {
        if isPrysm {
            return tintColor.opacity(0.22 * sb.settings.ccGlassOpacity)
        }
        return Color.black.opacity(0.32)
    }

    var body: some View {
        ZStack {
            Rectangle()
                .fill(.ultraThinMaterial)
                .overlay(Color.black.opacity(0.32))
                .ignoresSafeArea()
                .onTapGesture {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) {
                        sb.showControlCenter = false
                    }
                }

            VStack(spacing: 16) {
                if isPrysm { Spacer() }

                // Header
                HStack {
                    Text(isPrysm ? "Prysm CC" : "Control Center")
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                    Spacer()
                    Button {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                            sb.showControlCenter = false
                        }
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 24))
                            .foregroundColor(.white.opacity(0.75))
                    }
                }
                .padding(.top, isPrysm ? 8 : 54)

                // Top Row: Connectivity 2x2 + SpringBox Status Card
                HStack(spacing: 14) {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                        ccRoundToggle(icon: "airplane", active: airplaneOn, activeColor: .orange) {
                            airplaneOn.toggle()
                        }
                        ccRoundToggle(icon: "wifi", active: wifiOn, activeColor: .blue) {
                            wifiOn.toggle()
                        }
                        ccRoundToggle(icon: "dot.radiowaves.left.and.right", active: btOn, activeColor: tintColor) {
                            btOn.toggle()
                        }
                        ccRoundToggle(icon: "airplayaudio", active: airdropOn, activeColor: .indigo) {
                            airdropOn.toggle()
                        }
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, minHeight: 144)
                    .background(moduleBG)
                    .background(.ultraThinMaterial)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))

                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Image(systemName: "shippingbox.fill")
                                .foregroundColor(tintColor)
                            Spacer()
                            Text("iOS 17")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(.white.opacity(0.65))
                        }
                        Text("SpringBox")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(.white)
                        Text("\(sb.installedPackages.count) tweaks/pkgs")
                            .font(.system(size: 12))
                            .foregroundColor(.white.opacity(0.72))
                        Spacer()
                        HStack(spacing: 10) {
                            Button {
                                sb.showControlCenter = false
                                sb.activeApp = .sileo
                            } label: {
                                Text("Sileo")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(tintColor.opacity(0.85))
                                    .clipShape(Capsule())
                            }
                            Button {
                                sb.showControlCenter = false
                                sb.activeApp = .filza
                            } label: {
                                Text("Filza")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(Color.white.opacity(0.18))
                                    .clipShape(Capsule())
                            }
                        }
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, minHeight: 144)
                    .background(moduleBG)
                    .background(.ultraThinMaterial)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                }

                // Middle Row: Brightness + Volume Vertical Sliders + Action Buttons
                HStack(spacing: 14) {
                    verticalSlider(
                        value: $brightness,
                        icon: "sun.max.fill",
                        label: "Bright",
                        accent: tintColor
                    ) { newVal in
                        UIScreen.main.brightness = newVal
                    }

                    verticalSlider(
                        value: $volume,
                        icon: "speaker.wave.2.fill",
                        label: "Volume",
                        accent: tintColor
                    ) { _ in }

                    VStack(spacing: 14) {
                        // Dark Mode Toggle
                        Button {
                            sb.settings.darkModeEnabled.toggle()
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: sb.settings.darkModeEnabled ? "moon.fill" : "sun.max.fill")
                                    .font(.system(size: 18, weight: .semibold))
                                    .foregroundColor(sb.settings.darkModeEnabled ? .yellow : .white)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text("Appearance")
                                        .font(.system(size: 13, weight: .semibold))
                                    Text(sb.settings.darkModeEnabled ? "Dark" : "Light")
                                        .font(.system(size: 11))
                                        .opacity(0.75)
                                }
                                Spacer()
                            }
                            .foregroundColor(.white)
                            .padding(.horizontal, 14)
                            .frame(maxWidth: .infinity, minHeight: 68, maxHeight: 68)
                            .background(moduleBG)
                            .background(.ultraThinMaterial)
                            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                        }

                        // Lock + Respring Row
                        HStack(spacing: 12) {
                            Button {
                                withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                                    sb.showControlCenter = false
                                    sb.isLocked = true
                                }
                            } label: {
                                VStack(spacing: 4) {
                                    Image(systemName: "lock.fill")
                                        .font(.system(size: 18))
                                    Text("Lock")
                                        .font(.system(size: 11, weight: .semibold))
                                }
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity, minHeight: 68, maxHeight: 68)
                                .background(moduleBG)
                                .background(.ultraThinMaterial)
                                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                            }

                            Button {
                                sb.respring()
                            } label: {
                                VStack(spacing: 4) {
                                    Image(systemName: "arrow.clockwise")
                                        .font(.system(size: 18, weight: .bold))
                                    Text("Respring")
                                        .font(.system(size: 11, weight: .semibold))
                                }
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity, minHeight: 68, maxHeight: 68)
                                .background(tintColor.opacity(0.78))
                                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                            }
                        }
                    }
                }

                if !isPrysm { Spacer() }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, isPrysm ? 32 : 20)
        }
        .transition(.opacity.combined(with: .move(edge: isPrysm ? .bottom : .top)))
    }

    private func ccRoundToggle(icon: String, active: Bool, activeColor: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 19, weight: .semibold))
                .foregroundColor(.white)
                .frame(width: 50, height: 50)
                .background(active ? activeColor : Color.white.opacity(0.16))
                .clipShape(Circle())
        }
    }

    private func verticalSlider(
        value: Binding<CGFloat>,
        icon: String,
        label: String,
        accent: Color,
        onChange: @escaping (CGFloat) -> Void
    ) -> some View {
        GeometryReader { geo in
            ZStack(alignment: .bottom) {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(moduleBG)
                    .background(.ultraThinMaterial)
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))

                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(Color.white.opacity(0.88))
                    .frame(height: max(18, geo.size.height * value.wrappedValue))

                VStack {
                    Spacer()
                    Image(systemName: icon)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(value.wrappedValue > 0.25 ? .black.opacity(0.75) : .white)
                        .padding(.bottom, 14)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        let pct = 1.0 - (drag.location.y / geo.size.height)
                        let clamped = max(0.05, min(1.0, pct))
                        value.wrappedValue = clamped
                        onChange(clamped)
                    }
            )
        }
        .frame(width: 68, height: 150)
    }
}
