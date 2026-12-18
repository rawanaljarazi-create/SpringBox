import SwiftUI
import UIKit

struct FilzaFileItem: Identifiable {
    let id: String
    let url: URL
    let name: String
    let isDirectory: Bool
    let size: Int64
    let modified: Date
}

struct FilzaView: View {
    @EnvironmentObject var sb: SpringBoardState

    @State private var currentURL: URL = ContainerManager.shared.jbRootURL
    @State private var items: [FilzaFileItem] = []
    @State private var inspectingFile: FilzaFileItem? = nil
    @State private var shareURL: URL? = nil
    @State private var showNewFolderAlert: Bool = false
    @State private var newFolderName: String = ""

    private var rootURL: URL { ContainerManager.shared.jbRootURL }

    private var displayPath: String {
        let rel = currentURL.path.replacingOccurrences(of: rootURL.path, with: "")
        return rel.isEmpty ? "/var/jb" : "/var/jb\(rel)"
    }

    var body: some View {
        NavigationStack {
            List {
                // Path breadcrumb header
                Section {
                    HStack {
                        Image(systemName: "internaldrive.fill")
                            .foregroundColor(.blue)
                        Text(displayPath)
                            .font(.system(size: 13, weight: .semibold, design: .monospaced))
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer()
                        if currentURL.path != rootURL.path {
                            Button("Up") {
                                currentURL = currentURL.deletingLastPathComponent()
                                reload()
                            }
                            .font(.caption.bold())
                            .buttonStyle(.bordered)
                        }
                    }
                }

                Section("Contents (\(items.count))") {
                    if items.isEmpty {
                        Text("Empty directory")
                            .foregroundColor(.secondary)
                            .italic()
                    } else {
                        ForEach(items) { item in
                            Button {
                                if item.isDirectory {
                                    currentURL = item.url
                                    reload()
                                } else {
                                    inspectingFile = item
                                }
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: iconFor(item))
                                        .font(.system(size: 20))
                                        .foregroundColor(colorFor(item))
                                        .frame(width: 28)

                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.name)
                                            .font(.system(size: 15, weight: .medium))
                                            .foregroundColor(.primary)
                                            .lineLimit(1)
                                        Text(item.isDirectory
                                             ? "Folder"
                                             : ByteCountFormatter.string(fromByteCount: item.size, countStyle: .file))
                                            .font(.caption)
                                            .foregroundColor(.secondary)
                                    }
                                    Spacer()
                                    if !item.isDirectory {
                                        Button {
                                            shareURL = item.url
                                        } label: {
                                            Image(systemName: "square.and.arrow.up")
                                                .foregroundColor(.blue)
                                        }
                                        .buttonStyle(.borderless)
                                    } else {
                                        Image(systemName: "chevron.right")
                                            .font(.caption)
                                            .foregroundColor(.secondary)
                                    }
                                }
                            }
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) {
                                    try? FileManager.default.removeItem(at: item.url)
                                    reload()
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Filza")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        currentURL = rootURL
                        reload()
                    } label: {
                        Text("/var/jb").font(.caption.bold())
                    }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        newFolderName = ""
                        showNewFolderAlert = true
                    } label: {
                        Image(systemName: "folder.badge.plus")
                    }
                    Button {
                        sb.activeApp = nil
                    } label: {
                        Image(systemName: "house.fill")
                    }
                }
            }
            .alert("New Folder", isPresented: $showNewFolderAlert) {
                TextField("Folder name", text: $newFolderName)
                Button("Create") {
                    let clean = newFolderName.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !clean.isEmpty {
                        let dest = currentURL.appendingPathComponent(clean, isDirectory: true)
                        try? FileManager.default.createDirectory(at: dest, withIntermediateDirectories: true)
                        reload()
                    }
                }
                Button("Cancel", role: .cancel) {}
            }
            .sheet(item: $inspectingFile) { item in
                FilzaFileInspectorSheet(item: item) {
                    shareURL = item.url
                }
            }
            .sheet(isPresented: Binding(
                get: { shareURL != nil },
                set: { if !$0 { shareURL = nil } }
            )) {
                if let url = shareURL {
                    ActivityShareSheet(items: [url])
                }
            }
            .onAppear { reload() }
        }
    }

    private func reload() {
        let fm = FileManager.default
        let keys: [URLResourceKey] = [.isDirectoryKey, .fileSizeKey, .contentModificationDateKey]
        guard let urls = try? fm.contentsOfDirectory(at: currentURL, includingPropertiesForKeys: keys, options: []) else {
            items = []
            return
        }
        items = urls.map { u in
            let vals = try? u.resourceValues(forKeys: Set(keys))
            return FilzaFileItem(
                id: u.path,
                url: u,
                name: u.lastPathComponent,
                isDirectory: vals?.isDirectory ?? false,
                size: Int64(vals?.fileSize ?? 0),
                modified: vals?.contentModificationDate ?? Date()
            )
        }.sorted {
            if $0.isDirectory != $1.isDirectory { return $0.isDirectory }
            return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }

    private func iconFor(_ item: FilzaFileItem) -> String {
        if item.isDirectory { return "folder.fill" }
        switch item.url.pathExtension.lowercased() {
        case "png", "jpg", "jpeg", "webp": return "photo.fill"
        case "deb": return "shippingbox.fill"
        case "dylib": return "cpu.fill"
        case "json", "plist", "txt", "md", "xml": return "doc.text.fill"
        default: return "doc.fill"
        }
    }

    private func colorFor(_ item: FilzaFileItem) -> Color {
        if item.isDirectory { return .blue }
        switch item.url.pathExtension.lowercased() {
        case "png", "jpg", "jpeg": return .pink
        case "deb": return Color(hex: "2CB1BC")
        case "dylib": return .orange
        case "json", "plist", "txt": return .green
        default: return .secondary
        }
    }
}

struct FilzaFileInspectorSheet: View {
    @Environment(\.dismiss) var dismiss
    let item: FilzaFileItem
    let onShare: () -> Void

    var body: some View {
        let ext = item.url.pathExtension.lowercased()
        NavigationStack {
            Group {
                if ["png", "jpg", "jpeg"].contains(ext), let img = UIImage(contentsOfFile: item.url.path) {
                    VStack(spacing: 14) {
                        Image(uiImage: img)
                            .resizable()
                            .scaledToFit()
                            .frame(maxHeight: 360)
                            .padding()
                        Text("\(Int(img.size.width)) × \(Int(img.size.height)) px")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                } else if ["txt", "json", "plist", "xml", "md", "list", "control"].contains(ext),
                          let text = try? String(contentsOf: item.url, encoding: .utf8) {
                    ScrollView {
                        Text(String(text.prefix(16000)))
                            .font(.system(size: 12, design: .monospaced))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding()
                    }
                } else {
                    // Hex Dump preview for .dylib / .deb / Mach-O binaries
                    ScrollView {
                        Text(hexPreview(for: item.url))
                            .font(.system(size: 11.5, design: .monospaced))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding()
                    }
                }
            }
            .navigationTitle(item.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                            onShare()
                        }
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func hexPreview(for url: URL) -> String {
        guard let data = try? Data(contentsOf: url) else { return "Unable to read binary data." }
        let limit = min(data.count, 512)
        var lines: [String] = ["Binary Hex Preview (first \(limit) of \(data.count) bytes):", ""]
        for offset in stride(from: 0, to: limit, by: 16) {
            let end = min(offset + 16, limit)
            let chunk = data[offset..<end]
            let hex = chunk.map { String(format: "%02X", $0) }.joined(separator: " ")
            let ascii = chunk.map { ($0 >= 32 && $0 <= 126) ? String(UnicodeScalar($0)) : "." }.joined()
            lines.append(String(format: "%04X: %-47s  %@", offset, (hex as NSString).utf8String!, ascii))
        }
        return lines.joined(separator: "\n")
    }
}

struct ActivityShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
