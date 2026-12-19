import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

struct SettingsAppView: View {
    @EnvironmentObject var sb: SpringBoardState
    @EnvironmentObject var sileo: SileoStore

    @State private var selectedPhotoItem: PhotosPickerItem? = nil
    @State private var showIpaPicker: Bool = false
    @State private var ipaImportNotice: String? = nil

    var body: some View {
        NavigationStack {
            Form {
                // Header card
                Section {
                    HStack(spacing: 14) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(LinearGradient(colors: [Color(hex: "2CB1BC"), Color(hex: "1E3A8A")], startPoint: .topLeading, endPoint: .bottomTrailing))
                                .frame(width: 52, height: 52)
                            Image(systemName: "shippingbox.fill")
                                .font(.system(size: 24))
                                .foregroundColor(.white)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text("SpringBox Real SBHome")
                                .font(.headline)
                            Text(RealSpringBoardHost.runtimeSummary())
                                .font(.caption)
                                .foregroundColor(Color(hex: "2CB1BC"))
                            Text("DarwinFS /var/jb • \(DarwinFS.shared.activeDylibNames().count) active .dylib(s)")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                }

                // LiveContainer Guest .ipa Loader
                Section("LiveContainer Guest .ipa Loader") {
                    Button {
                        showIpaPicker = true
                    } label: {
                        Label("Import .ipa App to Home Screen", systemImage: "square.and.arrow.down.on.square")
                    }
                    if sb.guestApps.isEmpty {
                        Text("Import any decrypted/unsigned .ipa to patch its arm64 Mach-O (MH_EXECUTE -> MH_DYLIB) and add a real SBIconView to the Home Screen.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    } else {
                        ForEach(sb.guestApps) { guest in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(guest.displayName).font(.subheadline.weight(.semibold))
                                    Text(guest.bundleId).font(.caption2).foregroundColor(.secondary)
                                }
                                Spacer()
                                Button("Launch") {
                                    sb.activeApp = nil
                                    sb.launchGuestApp(bundleId: guest.bundleId)
                                }
                                .buttonStyle(.bordered)
                                .font(.caption.bold())
                            }
                        }
                    }
                }
                .fileImporter(isPresented: $showIpaPicker, allowedContentTypes: [.data, .item]) { result in
                    if case .success(let url) = result {
                        do {
                            let rec = try sb.importGuestIPA(at: url)
                            ipaImportNotice = "Imported \(rec.displayName) (\(rec.bundleId)) into /var/jb/Applications & patched arm64 Mach-O!"
                        } catch {
                            ipaImportNotice = "Import failed: \(error.localizedDescription)"
                        }
                    }
                }
                .alert("LiveContainer .ipa Import", isPresented: Binding(get: { ipaImportNotice != nil }, set: { if !$0 { ipaImportNotice = nil } })) {
                    Button("OK", role: .cancel) { ipaImportNotice = nil }
                } message: {
                    Text(ipaImportNotice ?? "")
                }

                // Wallpaper & Appearance
                Section("Wallpaper & Display") {
                    Toggle("Dark Mode", isOn: $sb.settings.darkModeEnabled)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(WallpaperPreset.all) { preset in
                                Button {
                                    sb.settings.wallpaperId = preset.id
                                    sb.settings.useCustomWallpaper = false
                                } label: {
                                    VStack(spacing: 4) {
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .fill(
                                                LinearGradient(
                                                    colors: preset.colors.prefix(3).map { Color(hex: $0) },
                                                    startPoint: .topLeading,
                                                    endPoint: .bottomTrailing
                                                )
                                            )
                                            .frame(width: 56, height: 84)
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                                    .stroke(
                                                        (!sb.settings.useCustomWallpaper && sb.settings.wallpaperId == preset.id) ? Color(hex: "2CB1BC") : Color.clear,
                                                        lineWidth: 3
                                                    )
                                            )
                                        Text(preset.name.components(separatedBy: " ").first ?? preset.name)
                                            .font(.caption2)
                                            .foregroundColor(.primary)
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 4)
                    }

                    PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                        Label("Choose Custom Wallpaper from Photos", systemImage: "photo.on.rectangle")
                    }
                    .onChange(of: selectedPhotoItem) { _, newItem in
                        guard let newItem else { return }
                        Task {
                            if let data = try? await newItem.loadTransferable(type: Data.self),
                               let uiImg = UIImage(data: data) {
                                sb.setCustomWallpaper(uiImg)
                            }
                        }
                    }
                }

                // Installed Tweak Preference Panes
                Section("Installed Tweaks") {
                    if sb.isTweakInstalled("com.springbox.tweak.cylinder") {
                        NavigationLink {
                            Form {
                                Toggle("Enable Cylinder Reborn", isOn: $sb.settings.cylinderEnabled)
                                Picker("3D Page Effect", selection: $sb.settings.cylinderEffect) {
                                    ForEach(CylinderEffect.allCases) { eff in
                                        Text(eff.rawValue).tag(eff)
                                    }
                                }
                            }
                            .navigationTitle("Cylinder Reborn")
                        } label: {
                            tweakRow("Cylinder Reborn", icon: "cube.transparent.fill", hex: "2CB1BC", detail: sb.settings.cylinderEffect.rawValue)
                        }
                    }

                    if sb.isTweakInstalled("com.springbox.tweak.snowboard") {
                        NavigationLink {
                            Form {
                                Toggle("Enable Snowboard", isOn: $sb.settings.snowboardEnabled)
                                Section("Available Themes (\(sb.availableThemes.count))") {
                                    ForEach(sb.availableThemes) { theme in
                                        Button {
                                            sb.settings.activeThemeId = theme.id
                                        } label: {
                                            HStack {
                                                VStack(alignment: .leading, spacing: 2) {
                                                    Text(theme.name).foregroundColor(.primary).font(.headline)
                                                    Text(theme.subtitle).foregroundColor(.secondary).font(.caption)
                                                }
                                                Spacer()
                                                if sb.settings.activeThemeId == theme.id {
                                                    Image(systemName: "checkmark.circle.fill")
                                                        .foregroundColor(Color(hex: "2CB1BC"))
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                            .navigationTitle("Snowboard")
                        } label: {
                            tweakRow("Snowboard", icon: "paintbrush.pointed.fill", hex: "EC4899", detail: sb.activeTheme.name)
                        }
                    }

                    if sb.isTweakInstalled("com.springbox.tweak.zeppelin") {
                        NavigationLink {
                            Form {
                                Toggle("Enable Zeppelin", isOn: $sb.settings.zeppelinEnabled)
                                TextField("Carrier Text / Emoji", text: $sb.settings.carrierText)
                                Section("Quick Presets") {
                                    ForEach(["SpringBox 5G", " iPhone", "⚡ Rootless", "Sileo 5G", "🔥"], id: \.self) { preset in
                                        Button(preset) { sb.settings.carrierText = preset }
                                    }
                                }
                            }
                            .navigationTitle("Zeppelin")
                        } label: {
                            tweakRow("Zeppelin", icon: "antenna.radiowaves.left.and.right", hex: "0EA5E9", detail: sb.settings.carrierText)
                        }
                    }

                    if sb.isTweakInstalled("com.springbox.tweak.fiveicondock") {
                        NavigationLink {
                            Form {
                                Toggle("Enable FiveIconDock", isOn: $sb.settings.fiveIconDockEnabled)
                                Stepper("Dock Icons: \(sb.settings.dockCount)", value: $sb.settings.dockCount, in: 4...6)
                            }
                            .navigationTitle("FiveIconDock")
                        } label: {
                            tweakRow("FiveIconDock", icon: "dock.rectangle", hex: "3B82F6", detail: "\(sb.settings.dockCount) icons")
                        }
                    }

                    if sb.isTweakInstalled("com.springbox.tweak.floatingdock") {
                        Toggle(isOn: $sb.settings.floatingDockEnabled) {
                            tweakRow("FloatingDockPlus", icon: "rectangle.roundedbottom.fill", hex: "6366F1", detail: nil)
                        }
                    }

                    if sb.isTweakInstalled("com.springbox.tweak.colorbadges") {
                        NavigationLink {
                            Form {
                                Toggle("Enable ColorBadges", isOn: $sb.settings.colorBadgesEnabled)
                                Picker("Badge Style", selection: $sb.settings.badgeColorMode) {
                                    ForEach(BadgeColorMode.allCases) { m in
                                        Text(m.rawValue).tag(m)
                                    }
                                }
                            }
                            .navigationTitle("ColorBadges")
                        } label: {
                            tweakRow("ColorBadges", icon: "app.badge.fill", hex: "F43F5E", detail: sb.settings.badgeColorMode.rawValue)
                        }
                    }

                    if sb.isTweakInstalled("com.springbox.tweak.prysm") {
                        NavigationLink {
                            Form {
                                Toggle("Enable Prysm / GlassCC", isOn: $sb.settings.prysmEnabled)
                                HStack {
                                    Text("Glass Opacity")
                                    Slider(value: $sb.settings.ccGlassOpacity, in: 0.3...1.0)
                                }
                                Section("CC Tint Color") {
                                    ForEach([("Sileo Teal", "2CB1BC"), ("Neon Pink", "EC4899"), ("Cyber Purple", "8B5CF6"), ("Ocean Blue", "0EA5E9"), ("Emerald", "10B981")], id: \.1) { item in
                                        Button {
                                            sb.settings.ccTintHex = item.1
                                        } label: {
                                            HStack {
                                                Circle().fill(Color(hex: item.1)).frame(width: 18, height: 18)
                                                Text(item.0).foregroundColor(.primary)
                                                Spacer()
                                                if sb.settings.ccTintHex == item.1 {
                                                    Image(systemName: "checkmark").foregroundColor(Color(hex: "2CB1BC"))
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                            .navigationTitle("Prysm / GlassCC")
                        } label: {
                            tweakRow("Prysm / GlassCC", icon: "switch.2", hex: "14B8A6", detail: sb.settings.prysmEnabled ? "On" : "Off")
                        }
                    }

                    if sb.isTweakInstalled("com.springbox.tweak.jellyfish") {
                        NavigationLink {
                            Form {
                                Toggle("Enable Jellyfish", isOn: $sb.settings.jellyfishEnabled)
                                Picker("Clock Style", selection: $sb.settings.lockClockStyle) {
                                    ForEach(LockClockStyle.allCases) { s in
                                        Text(s.rawValue).tag(s)
                                    }
                                }
                                Toggle("Clock Glow", isOn: $sb.settings.lockClockGlow)
                                Section("Clock Color") {
                                    ForEach([("Pure White", "FFFFFF"), ("Mint Teal", "2CB1BC"), ("Warm Gold", "FBBF24"), ("Neon Pink", "F472B6"), ("Ice Blue", "38BDF8")], id: \.1) { c in
                                        Button {
                                            sb.settings.lockClockColorHex = c.1
                                        } label: {
                                            HStack {
                                                Circle().fill(Color(hex: c.1)).frame(width: 18, height: 18)
                                                Text(c.0).foregroundColor(.primary)
                                                Spacer()
                                                if sb.settings.lockClockColorHex == c.1 {
                                                    Image(systemName: "checkmark").foregroundColor(Color(hex: "2CB1BC"))
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                            .navigationTitle("Jellyfish")
                        } label: {
                            tweakRow("Jellyfish", icon: "clock.badge.checkmark.fill", hex: "8B5CF6", detail: sb.settings.lockClockStyle.rawValue)
                        }
                    }

                    if sb.isTweakInstalled("com.springbox.tweak.atria") {
                        NavigationLink {
                            Form {
                                Toggle("Enable Atria Layout", isOn: $sb.settings.atriaEnabled)
                                Stepper("Grid Columns: \(sb.settings.gridColumns)", value: $sb.settings.gridColumns, in: 3...5)
                                VStack(alignment: .leading) {
                                    Text("Icon Scale: \(String(format: "%.2fx", sb.settings.iconScale))")
                                    Slider(value: $sb.settings.iconScale, in: 0.8...1.15)
                                }
                                VStack(alignment: .leading) {
                                    Text("Corner Radius: \(Int(sb.settings.iconCornerRadius)) pt")
                                    Slider(value: $sb.settings.iconCornerRadius, in: 8...30)
                                }
                            }
                            .navigationTitle("Atria Layout")
                        } label: {
                            tweakRow("Atria Layout", icon: "square.grid.3x3.fill", hex: "F59E0B", detail: "\(sb.settings.gridColumns) cols")
                        }
                    }

                    if sb.isTweakInstalled("com.springbox.tweak.nolabels") {
                        Toggle(isOn: $sb.settings.noLabelsEnabled) {
                            tweakRow("NoLabels", icon: "text.badge.minus", hex: "64748B", detail: nil)
                        }
                    }
                }

                // SpringBoard Actions & Container Info
                Section("SpringBoard & Container") {
                    let stats = ContainerManager.shared.containerSummary()
                    HStack {
                        Text("Container Files")
                        Spacer()
                        Text("\(stats.fileCount) files (\(ByteCountFormatter.string(fromByteCount: stats.totalBytes, countStyle: .file)))")
                            .foregroundColor(.secondary)
                    }

                    Button("Restore Hidden Icons") {
                        sb.restoreHiddenApps()
                    }

                    Button {
                        sb.respring()
                    } label: {
                        Label("Respring SpringBoard", systemImage: "arrow.clockwise")
                            .foregroundColor(Color(hex: "2CB1BC"))
                            .fontWeight(.semibold)
                    }
                }
            }
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        sb.activeApp = nil
                    } label: {
                        Image(systemName: "house.fill")
                    }
                }
            }
        }
    }

    private func tweakRow(_ title: String, icon: String, hex: String, detail: String?) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(.white)
                .frame(width: 30, height: 30)
                .background(Color(hex: hex))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            Text(title)
            if let detail {
                Spacer()
                Text(detail)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
    }
}
