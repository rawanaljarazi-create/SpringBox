import SwiftUI

struct SpringBoardView: View {
    @EnvironmentObject var sb: SpringBoardState
    @EnvironmentObject var sileo: SileoStore

    private var gridColumns: Int {
        if sb.isTweakInstalled("com.springbox.tweak.atria") && sb.settings.atriaEnabled {
            return min(max(sb.settings.gridColumns, 3), 5)
        }
        return 4
    }

    private var activeCylinder: CylinderEffect {
        if sb.isTweakInstalled("com.springbox.tweak.cylinder") && sb.settings.cylinderEnabled {
            return sb.settings.cylinderEffect
        }
        return .none
    }

    private var isFloatingDock: Bool {
        sb.isTweakInstalled("com.springbox.tweak.floatingdock") && sb.settings.floatingDockEnabled
    }

    var body: some View {
        ZStack {
            // 1. Wallpaper
            WallpaperView()

            // 2. Main Home Screen
            VStack(spacing: 0) {
                StatusBarView(
                    onTapLeft: {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.86)) {
                            sb.isLocked = true
                        }
                    },
                    onTapRight: {
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.85)) {
                            sb.showControlCenter = true
                        }
                    }
                )
                .padding(.top, 44)

                // Jiggle Mode Done Pill
                if sb.isJiggling {
                    HStack {
                        Text("Tap an icon to reorder • Tap - to hide")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundColor(.white.opacity(0.85))
                        Spacer()
                        Button {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                                sb.isJiggling = false
                            }
                        } label: {
                            Text("Done")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(.white)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 6)
                                .background(.ultraThinMaterial)
                                .clipShape(Capsule())
                        }
                    }
                    .padding(.horizontal, 22)
                    .padding(.top, 8)
                }

                // Swipeable Home Screen Pages with Cylinder Reborn 3D Effects
                GeometryReader { outerGeo in
                    let pageWidth = outerGeo.size.width
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 0) {
                            ForEach(0..<sb.pageCount, id: \.self) { pageIndex in
                                GeometryReader { pageGeo in
                                    let minX = pageGeo.frame(in: .named("springboardScroll")).minX
                                    let progress = minX / max(pageWidth, 1) // 0 = centered, -1 = left, +1 = right
                                    homePage(pageIndex)
                                        .modifier(CylinderPageModifier(effect: activeCylinder, progress: progress))
                                        .onChange(of: abs(progress) < 0.35) { _, isCenter in
                                            if isCenter { sb.currentPage = pageIndex }
                                        }
                                }
                                .frame(width: pageWidth, height: outerGeo.size.height)
                            }
                        }
                    }
                    .scrollTargetBehavior(.paging)
                    .coordinateSpace(name: "springboardScroll")
                }

                // Page Indicator Dots
                HStack(spacing: 8) {
                    ForEach(0..<sb.pageCount, id: \.self) { idx in
                        Circle()
                            .fill(idx == sb.currentPage ? Color.white : Color.white.opacity(0.35))
                            .frame(width: 7, height: 7)
                    }
                }
                .padding(.vertical, 8)

                // Dock
                dockView
                    .padding(.horizontal, isFloatingDock ? 26 : 16)
                    .padding(.bottom, isFloatingDock ? 22 : 14)
            }
            .ignoresSafeArea()

            // 3. Active Built-in App Overlay
            if let app = sb.activeApp {
                ZStack(alignment: .bottom) {
                    appContentView(app)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .ignoresSafeArea()

                    // Home Indicator Bar to return to SpringBoard
                    homeIndicatorBar
                }
                .transition(.asymmetric(
                    insertion: .scale(scale: 0.86).combined(with: .opacity),
                    removal: .scale(scale: 0.90).combined(with: .opacity)
                ))
                .zIndex(20)
            }

            // 4. Control Center Overlay
            if sb.showControlCenter {
                ControlCenterView()
                    .zIndex(30)
            }

            // 5. Lock Screen Overlay
            if sb.isLocked {
                LockScreenView()
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .zIndex(40)
            }

            // 6. Real Respring Transition Overlay
            if sb.isRespringing {
                RespringOverlayView()
                    .zIndex(50)
            }
        }
        .statusBarHidden(true)
        .preferredColorScheme(sb.settings.darkModeEnabled ? .dark : .light)
        .gesture(
            DragGesture(minimumDistance: 35)
                .onEnded { val in
                    guard sb.activeApp == nil && !sb.isLocked && !sb.showControlCenter else { return }
                    if val.startLocation.y < 140 && val.translation.height > 60 {
                        if val.startLocation.x > UIScreen.main.bounds.width * 0.5 {
                            withAnimation(.spring(response: 0.32, dampingFraction: 0.85)) {
                                sb.showControlCenter = true
                            }
                        } else {
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.86)) {
                                sb.isLocked = true
                            }
                        }
                    }
                }
        )
    }

    private func homePage(_ page: Int) -> some View {
        let items = sb.appsForPage(page)
        let cols = Array(repeating: GridItem(.flexible(), spacing: 14), count: gridColumns)
        let iconSize: CGFloat = gridColumns >= 5 ? 52 : (gridColumns == 3 ? 68 : 60)

        return ScrollView(.vertical, showsIndicators: false) {
            LazyVGrid(columns: cols, spacing: 20) {
                ForEach(items) { item in
                    AppIconView(item: item, showLabel: true, size: iconSize)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 22)
            .padding(.bottom, 24)
        }
    }

    private var dockView: some View {
        let dockItems = sb.dockApps
        let dockIconSize: CGFloat = dockItems.count >= 6 ? 48 : (dockItems.count == 5 ? 54 : 60)

        return HStack(spacing: dockItems.count >= 5 ? 10 : 18) {
            ForEach(dockItems) { item in
                AppIconView(item: item, showLabel: false, size: dockIconSize)
            }
        }
        .padding(.horizontal, isFloatingDock ? 18 : 16)
        .padding(.vertical, 13)
        .frame(maxWidth: isFloatingDock ? nil : .infinity)
        .background(.ultraThinMaterial)
        .background(Color.white.opacity(0.10))
        .clipShape(RoundedRectangle(cornerRadius: isFloatingDock ? 32 : 28, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: isFloatingDock ? 32 : 28, style: .continuous)
                .stroke(Color.white.opacity(0.22), lineWidth: 1)
        )
        .shadow(color: .black.opacity(isFloatingDock ? 0.35 : 0.18), radius: isFloatingDock ? 16 : 8, y: 6)
    }

    private var homeIndicatorBar: some View {
        VStack(spacing: 0) {
            Capsule()
                .fill(Color.primary.opacity(0.45))
                .frame(width: 138, height: 5)
                .padding(.vertical, 10)
        }
        .frame(maxWidth: .infinity)
        .background(Color.clear)
        .contentShape(Rectangle())
        .onTapGesture {
            closeActiveApp()
        }
        .gesture(
            DragGesture(minimumDistance: 15)
                .onEnded { val in
                    if val.translation.height < -25 {
                        closeActiveApp()
                    }
                }
        )
    }

    private func closeActiveApp() {
        withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
            sb.activeApp = nil
        }
    }

    @ViewBuilder
    private func appContentView(_ app: BuiltInApp) -> some View {
        switch app {
        case .sileo:
            SileoView()
        case .filza:
            FilzaView()
        case .settings:
            SettingsAppView()
        case .terminal:
            TerminalAppView()
        case .calculator:
            CalculatorAppView()
        case .notes:
            NotesAppView()
        }
    }
}

// MARK: - Cylinder Reborn 3D Page-Scroll Modifier
struct CylinderPageModifier: ViewModifier {
    let effect: CylinderEffect
    let progress: CGFloat // 0 centered, -1 scrolled left, +1 scrolled right

    func body(content: Content) -> some View {
        let clamped = max(-1.2, min(1.2, progress))
        switch effect {
        case .none:
            content

        case .cubeOutside:
            content
                .rotation3DEffect(
                    .degrees(Double(clamped) * 52),
                    axis: (x: 0, y: 1, z: 0),
                    anchor: clamped > 0 ? .leading : .trailing,
                    perspective: 0.55
                )

        case .cubeInside:
            content
                .rotation3DEffect(
                    .degrees(Double(-clamped) * 52),
                    axis: (x: 0, y: 1, z: 0),
                    anchor: clamped > 0 ? .leading : .trailing,
                    perspective: 0.55
                )

        case .spin:
            content
                .rotationEffect(.degrees(Double(clamped) * 180))
                .scaleEffect(max(0.55, 1.0 - abs(clamped) * 0.4))
                .opacity(max(0.15, 1.0 - abs(clamped) * 0.8))

        case .wheel:
            content
                .rotationEffect(.degrees(Double(clamped) * 32), anchor: .bottom)
                .offset(y: abs(clamped) * 55)

        case .pageFade:
            content
                .scaleEffect(max(0.84, 1.0 - abs(clamped) * 0.16))
                .opacity(max(0.05, 1.0 - abs(clamped) * 0.95))

        case .hinge:
            content
                .rotation3DEffect(
                    .degrees(Double(clamped) * 75),
                    axis: (x: 0, y: 1, z: 0),
                    anchor: .leading,
                    perspective: 0.45
                )
                .opacity(max(0.2, 1.0 - abs(clamped) * 0.65))

        case .vortex:
            content
                .rotation3DEffect(
                    .degrees(Double(clamped) * 85),
                    axis: (x: 0.3, y: 1, z: 0.4),
                    perspective: 0.5
                )
                .scaleEffect(max(0.45, 1.0 - abs(clamped) * 0.5))
                .opacity(max(0.1, 1.0 - abs(clamped) * 0.85))
        }
    }
}
