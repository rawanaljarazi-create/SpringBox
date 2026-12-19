import SwiftUI
import UIKit

struct SpringBoardView: View {
    @EnvironmentObject var sb: SpringBoardState
    @EnvironmentObject var sileo: SileoStore
    @State private var showSpotlight = false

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

    private var noLabelsActive: Bool {
        sb.isTweakInstalled("com.springbox.tweak.nolabels") && sb.settings.noLabelsEnabled
    }

    private var snowboardActive: Bool {
        sb.isTweakInstalled("com.springbox.tweak.snowboard") && sb.settings.snowboardEnabled
    }

    private var colorBadgesInstalled: Bool {
        sb.isTweakInstalled("com.springbox.tweak.colorbadges")
    }

    var body: some View {
        ZStack {
            // 1. Wallpaper (edge-to-edge)
            WallpaperView()

            // 2. Real SpringBoardHome.framework Home Screen
            VStack(spacing: 0) {
                // Jiggle Mode Done Pill
                if sb.isJiggling {
                    HStack {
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
                    .padding(.top, 6)
                }

                // Swipeable Home Screen Pages with Real SBIconView + Cylinder Reborn 3D Effects
                GeometryReader { outerGeo in
                    let pageWidth = outerGeo.size.width
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 0) {
                            ForEach(0..<sb.pageCount, id: \.self) { pageIndex in
                                GeometryReader { pageGeo in
                                    let minX = pageGeo.frame(in: .named("springboardScroll")).minX
                                    let progress = minX / max(pageWidth, 1)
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
                .padding(.top, 6)
                .padding(.bottom, 8)

                // iOS "Search" glass pill
                Button {
                    withAnimation(.easeOut(duration: 0.2)) { showSpotlight = true }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 12, weight: .semibold))
                        Text("Search")
                            .font(.system(size: 13, weight: .medium))
                    }
                    .foregroundColor(.white.opacity(0.92))
                    .padding(.horizontal, 12)
                    .frame(height: 30)
                    .background(.ultraThinMaterial)
                    .background(Color.white.opacity(0.10))
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .padding(.bottom, 10)

                // Real SBFloatingDockPlatterView Dock
                dockView
                    .padding(.horizontal, isFloatingDock ? 28 : 10)
                    .padding(.bottom, isFloatingDock ? 12 : 8)
            }
            .padding(.top, 16)

            // 3. Active Built-in App Overlay (respects safe areas; swipe-up bar pinned at real bottom edge)
            if let app = sb.activeApp {
                ZStack(alignment: .bottom) {
                    appContentView(app)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color(UIColor.systemBackground).ignoresSafeArea())

                    // Pinned strictly at the physical bottom edge (8pt up), never floating over content
                    bottomEdgeReturnStrip
                }
                .transition(.asymmetric(
                    insertion: .scale(scale: 0.88).combined(with: .opacity),
                    removal: .scale(scale: 0.92).combined(with: .opacity)
                ))
                .zIndex(20)
            }

            // 3b. Spotlight search
            if showSpotlight {
                SpotlightSearchView(isPresented: $showSpotlight)
                    .transition(.opacity)
                    .zIndex(25)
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
        .preferredColorScheme(sb.settings.darkModeEnabled ? .dark : .light)
        .onAppear {
            _ = RealSpringBoardHost.ensureFrameworksLoaded()
        }
        .sheet(item: $sb.activeGuestRecord) { rec in
            if let res = sb.activeGuestLaunchResult {
                GuestAppLaunchSheetView(record: rec, result: res)
                    .environmentObject(sb)
            }
        }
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

    private func realIconTile(item: AppIconItem, size: CGFloat, showLabel: Bool) -> some View {
        let labelVisible = showLabel && !noLabelsActive
        let cornerRadius: CGFloat = (sb.isTweakInstalled("com.springbox.tweak.atria") && sb.settings.atriaEnabled)
            ? max(6, min(size / 2, CGFloat(sb.settings.iconCornerRadius) * (size / 60.0)))
            : size * 0.2237
        let art = IconArtworkRenderer.renderIcon(
            item: item,
            size: size,
            themeId: sb.settings.activeThemeId,
            snowboardEnabled: snowboardActive,
            availableThemes: sb.availableThemes
        )
        let badgeStr: String? = item.badgeCount > 0 ? "\(item.badgeCount)" : nil
        let badgeCol = IconArtworkRenderer.badgeUIColor(
            item: item,
            settings: sb.settings,
            colorBadgesInstalled: colorBadgesInstalled
        )
        let hideClosure: (() -> Void)? = item.isDock ? nil : {
            withAnimation(.spring()) {
                sb.hideApp(item)
            }
        }

        return RealSBIconTile(
            item: item,
            size: size,
            showLabel: labelVisible,
            editing: sb.isJiggling,
            cornerRadius: cornerRadius,
            badgeText: badgeStr,
            badgeColor: badgeCol,
            image: art,
            onTap: {
                if sb.isJiggling {
                    withAnimation { sb.isJiggling = false }
                } else {
                    sb.launch(item)
                }
            },
            onLongPress: {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.78)) {
                    sb.isJiggling.toggle()
                }
            },
            onHide: hideClosure
        )
        .frame(width: max(size + 14, 68), height: labelVisible ? size + 20 : size)
    }

    private func homePage(_ page: Int) -> some View {
        let items = sb.appsForPage(page)
        let cols = Array(repeating: GridItem(.flexible(), spacing: 10), count: gridColumns)
        let iconSize: CGFloat = gridColumns >= 5 ? 54 : (gridColumns == 3 ? 68 : 63)

        return ScrollView(.vertical, showsIndicators: false) {
            LazyVGrid(columns: cols, spacing: 22) {
                ForEach(items) { item in
                    realIconTile(item: item, size: iconSize, showLabel: true)
                }
            }
            .padding(.horizontal, 22)
            .padding(.top, 6)
            .padding(.bottom, 20)
        }
    }

    private var dockView: some View {
        let dockItems = sb.dockApps
        let dockIconSize: CGFloat = dockItems.count >= 6 ? 50 : (dockItems.count == 5 ? 56 : 62)
        let dockRadius: CGFloat = isFloatingDock ? 34 : 38

        return ZStack {
            // Real Apple SBFloatingDockPlatterView with translucent frosted glass
            RealSBDockPlatterView(cornerRadius: dockRadius, floatingStyle: isFloatingDock)
                .frame(height: dockIconSize + 26)
                .allowsHitTesting(false)

            HStack(spacing: dockItems.count >= 5 ? 6 : 12) {
                ForEach(dockItems) { item in
                    realIconTile(item: item, size: dockIconSize, showLabel: false)
                }
            }
            .padding(.horizontal, isFloatingDock ? 14 : 12)
        }
        .frame(maxWidth: isFloatingDock ? nil : .infinity)
        .shadow(color: .black.opacity(isFloatingDock ? 0.32 : 0.16), radius: isFloatingDock ? 14 : 8, y: 5)
    }

    /// Subtle swipe-up/tap strip pinned strictly to the bottom physical edge so it never floats over app UI.
    private var bottomEdgeReturnStrip: some View {
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: 24)
            .contentShape(Rectangle())
            .overlay(alignment: .bottom) {
                Capsule()
                    .fill(Color.primary.opacity(0.28))
                    .frame(width: 134, height: 4.5)
                    .padding(.bottom, 7)
            }
            .ignoresSafeArea(.container, edges: .bottom)
            .onTapGesture {
                closeActiveApp()
            }
            .gesture(
                DragGesture(minimumDistance: 12)
                    .onEnded { val in
                        if val.translation.height < -20 {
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
        case .realSB:
            RealSBHomeView()
        }
    }
}

// MARK: - Cylinder Reborn 3D Page-Scroll Modifier
struct CylinderPageModifier: ViewModifier {
    let effect: CylinderEffect
    let progress: CGFloat

    func body(content: Content) -> some View {
        let clamped = max(-1.2, min(1.2, progress))
        switch effect {
        case .none:
            content
        case .cubeOutside:
            content
                .rotation3DEffect(.degrees(Double(clamped) * 58), axis: (x: 0, y: 1, z: 0), anchor: clamped > 0 ? .leading : .trailing, perspective: 0.65)
                .opacity(1.0 - abs(Double(clamped)) * 0.25)
        case .cubeInside:
            content
                .rotation3DEffect(.degrees(Double(-clamped) * 55), axis: (x: 0, y: 1, z: 0), anchor: clamped > 0 ? .leading : .trailing, perspective: 0.65)
        case .spin:
            content
                .rotationEffect(.degrees(Double(clamped) * 180))
                .scaleEffect(max(0.4, 1.0 - abs(clamped) * 0.45))
                .opacity(1.0 - abs(Double(clamped)) * 0.6)
        case .wheel:
            content
                .rotationEffect(.degrees(Double(clamped) * 32), anchor: .bottom)
                .offset(y: abs(clamped) * 45)
        case .pageFade:
            content
                .opacity(max(0.0, 1.0 - abs(Double(clamped)) * 1.1))
                .scaleEffect(1.0 - abs(clamped) * 0.08)
        case .hinge:
            content
                .rotation3DEffect(.degrees(Double(clamped) * 80), axis: (x: 0, y: 1, z: 0), anchor: .leading, perspective: 0.5)
                .opacity(1.0 - abs(Double(clamped)) * 0.5)
        case .vortex:
            content
                .rotationEffect(.degrees(Double(clamped) * 360))
                .scaleEffect(max(0.15, 1.0 - abs(clamped) * 0.85))
                .opacity(max(0.0, 1.0 - abs(Double(clamped)) * 0.9))
        }
    }
}

// MARK: - Spotlight Search (iOS Search pill)

struct SpotlightSearchView: View {
    @EnvironmentObject var sb: SpringBoardState
    @Binding var isPresented: Bool
    @State private var query = ""
    @FocusState private var focused: Bool

    private var results: [AppIconItem] {
        let visible = sb.apps.filter { !$0.isHidden }
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if q.isEmpty { return Array(visible.prefix(8)) }
        return visible.filter { $0.name.lowercased().contains(q) || $0.bundleId.lowercased().contains(q) }
    }

    var body: some View {
        ZStack {
            Rectangle()
                .fill(.ultraThinMaterial)
                .ignoresSafeArea()
                .onTapGesture { close() }

            VStack(spacing: 14) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(.white.opacity(0.7))
                    TextField("Search", text: $query)
                        .foregroundColor(.white)
                        .focused($focused)
                        .submitLabel(.go)
                        .onSubmit {
                            if let first = results.first { open(first) }
                        }
                    if !query.isEmpty {
                        Button { query = "" } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundColor(.white.opacity(0.6))
                        }
                    }
                }
                .padding(.horizontal, 14)
                .frame(height: 44)
                .background(Color.white.opacity(0.16))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .padding(.horizontal, 16)

                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(results) { item in
                            Button { open(item) } label: {
                                HStack(spacing: 12) {
                                    Image(uiImage: IconArtworkRenderer.renderIcon(
                                        item: item,
                                        size: 40,
                                        themeId: sb.settings.activeThemeId,
                                        snowboardEnabled: sb.isTweakInstalled("com.springbox.tweak.snowboard") && sb.settings.snowboardEnabled,
                                        availableThemes: sb.availableThemes
                                    ))
                                    .resizable()
                                    .frame(width: 40, height: 40)
                                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.name)
                                            .font(.system(size: 16, weight: .medium))
                                            .foregroundColor(.white)
                                        Text(item.bundleId)
                                            .font(.system(size: 11))
                                            .foregroundColor(.white.opacity(0.55))
                                    }
                                    Spacer()
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 9)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                        if results.isEmpty {
                            Text("No Results")
                                .foregroundColor(.white.opacity(0.7))
                                .padding(.top, 30)
                        }
                    }
                    .background(Color.black.opacity(0.22))
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .padding(.horizontal, 16)
                }
                Spacer(minLength: 0)
            }
            .padding(.top, 12)
        }
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { focused = true }
        }
    }

    private func open(_ item: AppIconItem) {
        close()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            sb.launch(item)
        }
    }

    private func close() {
        focused = false
        withAnimation(.easeOut(duration: 0.18)) { isPresented = false }
    }
}
