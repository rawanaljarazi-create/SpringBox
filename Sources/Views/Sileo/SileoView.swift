import SwiftUI
import UniformTypeIdentifiers

struct SileoView: View {
    @EnvironmentObject var sb: SpringBoardState
    @EnvironmentObject var sileo: SileoStore

    @State private var selectedTab: Int = 0
    @State private var selectedPackage: APTPackage? = nil
    @State private var showQueueSheet: Bool = false
    @State private var showAddSourceSheet: Bool = false
    @State private var searchQuery: String = ""
    @State private var selectedSourceForBrowse: APTSource? = nil
    @State private var showDebImporter: Bool = false
    @State private var showIpaImporter: Bool = false
    @State private var importAlertMessage: String? = nil

    private let sileoTeal = Color(hex: "2CB1BC")

    var body: some View {
        ZStack(alignment: .bottom) {
            TabView(selection: $selectedTab) {
                featuredTab
                    .tabItem { Label("Featured", systemImage: "star.fill") }
                    .tag(0)

                newsTab
                    .tabItem { Label("News", systemImage: "newspaper.fill") }
                    .tag(1)

                sourcesTab
                    .tabItem { Label("Sources", systemImage: "globe") }
                    .tag(2)

                installedTab
                    .tabItem { Label("Packages", systemImage: "shippingbox.fill") }
                    .tag(3)

                searchTab
                    .tabItem { Label("Search", systemImage: "magnifyingglass") }
                    .tag(4)
            }
            .tint(sileoTeal)

            // Floating Bottom Queue Pill
            if !sileo.queue.isEmpty || sileo.isProcessingQueue || sileo.queueDone {
                Button {
                    showQueueSheet = true
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: sileo.isProcessingQueue ? "arrow.triangle.2.circlepath" : "tray.full.fill")
                            .font(.system(size: 16, weight: .bold))
                        Text(sileo.isProcessingQueue ? "Installing..." : (sileo.queueDone ? "Queue Complete • Respring" : "Queued: \(sileo.queue.count) package(s)"))
                            .font(.system(size: 14, weight: .bold))
                        Spacer()
                        Text("Open")
                            .font(.system(size: 13, weight: .semibold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(Color.white.opacity(0.22))
                            .clipShape(Capsule())
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 13)
                    .background(sileoTeal)
                    .clipShape(Capsule())
                    .shadow(color: sileoTeal.opacity(0.45), radius: 10, y: 4)
                    .padding(.horizontal, 18)
                    .padding(.bottom, 76)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .sheet(item: $selectedPackage) { pkg in
            PackageDetailSheet(package: pkg)
        }
        .sheet(isPresented: $showQueueSheet) {
            QueueSheetView()
        }
        .sheet(isPresented: $showAddSourceSheet) {
            AddSourceSheetView()
        }
        .sheet(item: $selectedSourceForBrowse) { src in
            SourcePackagesSheet(source: src) { pkg in
                selectedSourceForBrowse = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                    selectedPackage = pkg
                }
            }
        }
    }

    // MARK: - Tab 0: Featured
    private var featuredTab: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    // Hero Banner
                    VStack(alignment: .leading, spacing: 8) {
                        Text("CONTAINERIZED SILEO")
                            .font(.system(size: 11, weight: .heavy))
                            .tracking(1.4)
                            .foregroundColor(.white.opacity(0.85))
                        Text("SpringBox Tweaks & Themes")
                            .font(.system(size: 26, weight: .bold, design: .rounded))
                            .foregroundColor(.white)
                        Text("Install live SpringBoard tweaks or pull real .deb icon themes from Chariz, Havoc, or any APT repo into /var/jb.")
                            .font(.system(size: 13.5))
                            .foregroundColor(.white.opacity(0.88))
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        LinearGradient(
                            colors: [sileoTeal, Color(hex: "0E7490"), Color(hex: "1E3A8A")],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .padding(.horizontal)

                    // Featured Tweaks Horizontal Carousel
                    Text("Featured Tweaks")
                        .font(.title3.bold())
                        .padding(.horizontal)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 14) {
                            ForEach(sileo.builtInPackages.filter { $0.section == "Tweaks" }) { pkg in
                                featuredCard(pkg)
                            }
                        }
                        .padding(.horizontal)
                    }

                    // Featured Snowboard Themes
                    Text("Snowboard Themes")
                        .font(.title3.bold())
                        .padding(.horizontal)

                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                        ForEach(sileo.builtInPackages.filter { $0.section == "Themes" }) { pkg in
                            themeCard(pkg)
                        }
                    }
                    .padding(.horizontal)
                    .padding(.bottom, 120)
                }
                .padding(.top, 12)
            }
            .navigationTitle("Featured")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        sb.activeApp = nil
                    } label: {
                        Image(systemName: "house.fill")
                            .foregroundColor(sileoTeal)
                    }
                }
            }
        }
    }

    private func featuredCard(_ pkg: APTPackage) -> some View {
        let installed = sb.installedPackages[pkg.packageId] != nil
        return Button {
            selectedPackage = pkg
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Image(systemName: pkg.iconSystemName ?? "shippingbox.fill")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(width: 44, height: 44)
                        .background(Color(hex: pkg.accentHex ?? "2CB1BC"))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    Spacer()
                    Text(installed ? "INSTALLED" : "GET")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(installed ? .secondary : sileoTeal)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(installed ? Color.secondary.opacity(0.15) : sileoTeal.opacity(0.16))
                        .clipShape(Capsule())
                }
                Text(pkg.name)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(.primary)
                    .lineLimit(1)
                Text(pkg.description)
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            .padding(14)
            .frame(width: 210, alignment: .leading)
            .background(Color(.secondarySystemGroupedBackground))
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func themeCard(_ pkg: APTPackage) -> some View {
        let installed = sb.installedPackages[pkg.packageId] != nil
        return Button {
            selectedPackage = pkg
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: pkg.iconSystemName ?? "paintbrush.fill")
                        .foregroundColor(.white)
                        .frame(width: 36, height: 36)
                        .background(Color(hex: pkg.accentHex ?? "2CB1BC"))
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    Spacer()
                    if installed {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundColor(sileoTeal)
                    }
                }
                Text(pkg.name)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.primary)
                Text(pkg.version)
                    .font(.system(size: 11.5))
                    .foregroundColor(.secondary)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.secondarySystemGroupedBackground))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Tab 1: News
    private var newsTab: some View {
        NavigationStack {
            List {
                Section("SpringBox Container Updates") {
                    newsRow(title: "SpringBox 1.0 Released", subtitle: "Virtual SpringBoard + Containerized Sileo + Filza all running in /var/jb.", date: "Today")
                    newsRow(title: "Real APT & .deb Support", subtitle: "Refresh Chariz, Havoc, or any custom APT repo. Snowboard auto-detects extracted IconBundles PNG themes.", date: "Today")
                    newsRow(title: "Cylinder Reborn 3D Effects", subtitle: "7 smooth 3D page-scroll animations configurable live in Settings.", date: "Built-in")
                }
                Section("Recently Discovered Remote Packages") {
                    let remoteSample = Array(sileo.allPackages.filter { !$0.isBuiltIn }.prefix(12))
                    if remoteSample.isEmpty {
                        Text("Pull to refresh in Sources to load live packages from Chariz & Havoc.")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    } else {
                        ForEach(remoteSample) { pkg in
                            packageRow(pkg)
                        }
                    }
                }
            }
            .navigationTitle("News")
        }
    }

    private func newsRow(title: String, subtitle: String, date: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title).font(.headline)
                Spacer()
                Text(date).font(.caption).foregroundColor(.secondary)
            }
            Text(subtitle).font(.subheadline).foregroundColor(.secondary)
        }
        .padding(.vertical, 4)
    }

    // MARK: - Tab 2: Sources
    private var sourcesTab: some View {
        NavigationStack {
            List {
                Section("Repositories") {
                    ForEach(sileo.sources) { src in
                        Button {
                            selectedSourceForBrowse = src
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: src.iconSystemName)
                                    .font(.system(size: 18, weight: .semibold))
                                    .foregroundColor(.white)
                                    .frame(width: 38, height: 38)
                                    .background(src.isBuiltIn ? sileoTeal : Color.indigo)
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(src.name)
                                        .font(.system(size: 15, weight: .semibold))
                                        .foregroundColor(.primary)
                                    Text(src.url)
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                        .lineLimit(1)
                                    if let err = src.lastError {
                                        Text(err)
                                            .font(.caption2)
                                            .foregroundColor(.red)
                                            .lineLimit(2)
                                    }
                                }
                                Spacer()
                                Text("\(src.isBuiltIn ? sileo.builtInPackages.count : src.packageCount)")
                                    .font(.caption.bold())
                                    .foregroundColor(.secondary)
                                Image(systemName: "chevron.right")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            .padding(.vertical, 3)
                        }
                        .swipeActions(edge: .trailing) {
                            if !src.isBuiltIn {
                                Button(role: .destructive) {
                                    sileo.removeSource(src)
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                        }
                    }
                }
            }
            .refreshable {
                await sileo.refreshAllSources()
            }
            .navigationTitle("Sources")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        Task { await sileo.refreshAllSources() }
                    } label: {
                        if sileo.isRefreshing {
                            ProgressView()
                        } else {
                            Label("Refresh", systemImage: "arrow.clockwise")
                        }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showAddSourceSheet = true
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 17, weight: .semibold))
                    }
                }
            }
        }
    }

    // MARK: - Tab 3: Installed Packages
    private var installedTab: some View {
        let records = Array(sb.installedPackages.values).sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        return NavigationStack {
            List {
                Section("Installed in /var/jb (\(records.count))") {
                    ForEach(records) { rec in
                        HStack(spacing: 12) {
                            Image(systemName: rec.isBuiltIn ? "wand.and.stars" : "shippingbox.fill")
                                .foregroundColor(.white)
                                .frame(width: 36, height: 36)
                                .background(rec.isBuiltIn ? sileoTeal : Color.blue)
                                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(rec.name).font(.system(size: 15, weight: .semibold))
                                Text("\(rec.packageId) • v\(rec.version)")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                if !rec.extractedFiles.isEmpty {
                                    Text("\(rec.extractedFiles.count) file(s) in /var/jb")
                                        .font(.caption2)
                                        .foregroundColor(sileoTeal)
                                }
                            }
                            Spacer()
                            Button("Remove") {
                                sileo.enqueueRemove(rec)
                            }
                            .font(.caption.bold())
                            .foregroundColor(.red)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Color.red.opacity(0.14))
                            .clipShape(Capsule())
                        }
                    }
                }
            }
            .navigationTitle("Packages")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button { showDebImporter = true } label: {
                            Label("Import .deb Package", systemImage: "shippingbox.badge.plus")
                        }
                        Button { showIpaImporter = true } label: {
                            Label("Import .ipa App (LiveContainer)", systemImage: "app.badge.plus")
                        }
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .foregroundColor(sileoTeal)
                    }
                }
            }
            .fileImporter(isPresented: $showDebImporter, allowedContentTypes: [.data, .item]) { result in
                if case .success(let url) = result {
                    do {
                        let rec = try sb.importLocalDeb(at: url)
                        importAlertMessage = "Installed \(rec.name) (\(rec.version)) into /var/jb. Respring to apply."
                    } catch {
                        importAlertMessage = "Failed to import .deb: \(error.localizedDescription)"
                    }
                }
            }
            .fileImporter(isPresented: $showIpaImporter, allowedContentTypes: [.data, .item]) { result in
                if case .success(let url) = result {
                    do {
                        let rec = try sb.importGuestIPA(at: url)
                        importAlertMessage = "Imported \(rec.displayName) (\(rec.bundleId)) & patched arm64 Mach-O! Added to real SpringBoardHome Page 2."
                    } catch {
                        importAlertMessage = "Failed to import .ipa: \(error.localizedDescription)"
                    }
                }
            }
            .alert("SpringBox Package Import", isPresented: Binding(get: { importAlertMessage != nil }, set: { if !$0 { importAlertMessage = nil } })) {
                Button("Respring") {
                    importAlertMessage = nil
                    sb.respring()
                }
                Button("OK", role: .cancel) { importAlertMessage = nil }
            } message: {
                Text(importAlertMessage ?? "")
            }
        }
    }

    // MARK: - Tab 4: Search
    private var searchTab: some View {
        let filtered: [APTPackage] = {
            let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if q.isEmpty { return Array(sileo.allPackages.prefix(80)) }
            return Array(sileo.allPackages.filter {
                $0.name.lowercased().contains(q) ||
                $0.packageId.lowercased().contains(q) ||
                $0.description.lowercased().contains(q) ||
                $0.section.lowercased().contains(q)
            }.prefix(120))
        }()

        return NavigationStack {
            List {
                ForEach(filtered) { pkg in
                    packageRow(pkg)
                }
            }
            .searchable(text: $searchQuery, prompt: "Search tweaks, themes, .debs...")
            .navigationTitle("Search")
        }
    }

    private func packageRow(_ pkg: APTPackage) -> some View {
        let installed = sb.installedPackages[pkg.packageId] != nil
        return Button {
            selectedPackage = pkg
        } label: {
            HStack(spacing: 12) {
                Image(systemName: pkg.iconSystemName ?? "shippingbox.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(width: 36, height: 36)
                    .background(Color(hex: pkg.accentHex ?? "2CB1BC"))
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(pkg.name)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.primary)
                    Text("\(pkg.author) • \(pkg.version)")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                if installed {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(sileoTeal)
                }
            }
        }
    }
}

// MARK: - Package Detail Sheet
struct PackageDetailSheet: View {
    @EnvironmentObject var sb: SpringBoardState
    @EnvironmentObject var sileo: SileoStore
    @Environment(\.dismiss) var dismiss
    let package: APTPackage

    private let sileoTeal = Color(hex: "2CB1BC")

    var body: some View {
        let installedRec = sb.installedPackages[package.packageId]
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HStack(spacing: 14) {
                        Image(systemName: package.iconSystemName ?? "shippingbox.fill")
                            .font(.system(size: 28, weight: .bold))
                            .foregroundColor(.white)
                            .frame(width: 64, height: 64)
                            .background(Color(hex: package.accentHex ?? "2CB1BC"))
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

                        VStack(alignment: .leading, spacing: 4) {
                            Text(package.name)
                                .font(.title2.bold())
                            Text(package.author)
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                            Text("\(package.section) • v\(package.version)")
                                .font(.caption)
                                .foregroundColor(sileoTeal)
                        }
                        Spacer()
                    }

                    // Primary Action Button
                    if let rec = installedRec {
                        Button {
                            sileo.enqueueRemove(rec)
                            dismiss()
                        } label: {
                            Text("Queue Uninstall")
                                .font(.headline)
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 13)
                                .background(Color.red)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))