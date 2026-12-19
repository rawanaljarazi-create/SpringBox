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

    @State private var currentURL: URL = DarwinFS.shared.jbRootURL
    @State private var items: [FilzaFileItem] = []
    @State private var inspectingFile: FilzaFileItem? = nil
    @State private var showNewFolderAlert = false
    @State private var newFolderName = ""
    @State private var showNewFileAlert = false
    @State private var newFileName = ""
    @State private var renamingItem: FilzaFileItem? = nil
    @State private var renameText = ""

    private var rootURL: URL { DarwinFS.shared.darwinRootURL }

    private var displayPath: String {
        DarwinFS.shared.virtualPath(for: currentURL)
    }

    private let bookmarks: [(String, String)] = [
        ("/", "/"),
        ("/var/jb", "/var/jb"),
        ("DynamicLibraries", "/var/jb/Library/MobileSubstrate/DynamicLibraries"),
        ("dpkg", "/var/jb/Library/dpkg"),
        ("Preferences", "/var/jb/var/mobile/Library/Preferences"),
        ("Applications", "/var/jb/Applications"),
        ("Themes", "/var/jb/Library/Themes"),
    ]

    var body: some View {
        NavigationStack {
            List {
                // Quick-jump DarwinFS Bookmarks
                Section {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(bookmarks, id: \.1) { label, vpath in
                                Button(label) {
                                    currentURL = DarwinFS.shared.url(forVirtualPath: vpath)
                                    reload()
                                }
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(displayPath == vpath ? Color.blue : Color.blue.opacity(0.14))
                                .foregroundColor(displayPath == vpath ? .white : .blue)
                                .clipShape(Capsule())
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }

                // Current virtual path header
                Section {
                    HStack {
                        Image(systemName: "internaldrive.fill")
                            .foregroundColor(.blue)
                        Text(displayPath)
                            .font(.system(size: 13, weight: .semibold, design: .monospaced))
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer()
                        if currentURL.standardizedFileURL.path != rootURL.standardizedFileURL.path {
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
                                            .font(.system(size: 14.5, weight: .medium))
                                            .foregroundColor(.primary)
                                            .lineLimit(1)
                                        Text(item.isDirectory ? "Directory" : ByteCountFormatter.string(fromByteCount: item.size, countStyle: .file))
                                            .font(.caption2)
                                            .foregroundColor(.secondary)
                                    }
                                    Spacer()
                                    if item.isDirectory {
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
                                Button {
                                    renamingItem = item
                                    renameText = item.name
                                } label: {
                                    Label("Rename", systemImage: "pencil")
                                }
                                .tint(.orange)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Filza")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Close") { sb.activeApp = nil }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button { showNewFolderAlert = true } label: {
                            Label("New Folder", systemImage: "folder.badge.plus")
                        }
                        Button { showNewFileAlert = true } label: {
                            Label("New File", systemImage: "doc.badge.plus")
                        }
                        Button { reload() } label: {
                            Label("Refresh", systemImage: "arrow.clockwise")
                        }
                    } label: {
                        Image(systemName: "plus.circle")
                    }
                }
            }
            .onAppear { reload() }
            .alert("New Folder", isPresented: $showNewFolderAlert) {
                TextField("Folder name", text: $newFolderName)
                Button("Create") {
                    let trimmed = newFolderName.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty {
                        try? FileManager.default.createDirectory(at: currentURL.appendingPathComponent(trimmed), withIntermediateDirectories: true)
                        newFolderName = ""
                        reload()
                    }
                }
                Button("Cancel", role: .cancel) { newFolderName = "" }
            }
            .alert("New File", isPresented: $showNewFileAlert) {
                TextField("Filename (e.g. notes.txt)", text: $newFileName)
                Button("Create") {
                    let trimmed = newFileName.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty {
                        let dest = currentURL.appendingPathComponent(trimmed)
                        try? "".write(to: dest, atomically: true, encoding: .utf8)
                        newFileName = ""
                        reload()
                    }
                }
                Button("Cancel", role: .cancel) { newFileName = "" }
            }
            .alert("Rename Item", isPresented: Binding(get: { renamingItem != nil }, set: { if !$0 { renamingItem = nil } })) {
                TextField("New name", text: $renameText)
                Button("Rename") {
                    if let target = renamingItem {
                        let trimmed = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !trimmed.isEmpty {
                            let dest = target.url.deletingLastPathComponent().appendingPathComponent(trimmed)
                            try? FileManager.default.moveItem(at: target.url, to: dest)
                            reload()
                        }
                    }
                    renamingItem = nil
                }
                Button("Cancel", role: .cancel) { renamingItem = nil }
            }
            .sheet(item: $inspectingFile) { file in
                FilzaFileInspectorSheet(file: file, onSaved: { reload() })
            }
        }
    }

    private func reload() {
        let fm = FileManager.default
        guard let urls = try? fm.contentsOfDirectory(
            at: currentURL,
            includingPropertiesForKeys: [.isDirectoryKey, .fileSizeKey, .contentModificationDateKey]
        ) else {
            items = []
            return
        }
        items = urls.map { url in
            let vals = try? url.resourceValues(forKeys: [.isDirectoryKey, .fileSizeKey, .contentModificationDateKey])
            return FilzaFileItem(
                id: url.path,
                url: url,
                name: url.lastPathComponent,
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
        case "dylib": return "cpu.fill"
        case "plist", "json", "sources": return "doc.text.fill"
        case "deb", "ipa": return "shippingbox.fill"
        case "png", "jpg", "jpeg": return "photo.fill"
        default: return "doc.fill"
        }
    }

    private func colorFor(_ item: FilzaFileItem) -> Color {
        if item.isDirectory { return .blue }
        switch item.url.pathExtension.lowercased() {
        case "dylib": return .green
        case "plist", "json": return .orange
        case "deb", "ipa": return Color(hex: "2CB1BC")
        case "png", "jpg": return .purple
        default: return .secondary
        }
    }
}

private struct FilzaFileInspectorSheet: View {
    let file: FilzaFileItem
    let onSaved: () -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var textContent: String = ""
    @State private var isEditableText: Bool = false
    @State private var machOInfo: String? = nil
    @State private var imagePreview: UIImage? = nil
    @State private var savedNotice = false

    var body: some View {
        NavigationStack {
            Group {
                if let img = imagePreview {
                    VStack(spacing: 16) {
                        Image(uiImage: img)
                            .resizable()
                            .scaledToFit()
                            .frame(maxHeight: 320)
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                        Text(DarwinFS.shared.virtualPath(for: file.url))
                            .font(.caption.monospaced())
                            .foregroundColor(.secondary)
                    }
                    .padding()
                } else if let machO = machOInfo {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Mach-O Binary Inspector")
                                .font(.headline)
                            Text(machO)
                                .font(.system(size: 13, design: .monospaced))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding()
                                .background(Color(.secondarySystemGroupedBackground))
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                        .padding()
                    }
                } else if isEditableText {
                    TextEditor(text: $textContent)
                        .font(.system(size: 13, design: .monospaced))
                        .padding(8)
                } else {
                    Text("Binary file (\(ByteCountFormatter.string(fromByteCount: file.size, countStyle: .file)))")
                        .foregroundColor(.secondary)
                }
            }
            .navigationTitle(file.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Done") { dismiss() }
                }
                if isEditableText {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(savedNotice ? "Saved ✓" : "Save") {
                            try? textContent.write(to: file.url, atomically: true, encoding: .utf8)
                            savedNotice = true
                            onSaved()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { savedNotice = false }
                        }
                        .bold()
                    }
                }
            }
            .onAppear { loadContent() }
        }
    }

    private func loadContent() {
        let ext = file.url.pathExtension.lowercased()
        if ["png", "jpg", "jpeg"].contains(ext), let img = UIImage(contentsOfFile: file.url.path) {
            imagePreview = img
            return
        }
        let machO = DarwinFS.shared.machOHeaderInfo(at: file.url)
        if machO.contains("MH_MAGIC_64") {
            machOInfo = machO
            return
        }
        if let str = try? String(contentsOf: file.url, encoding: .utf8) {
            textContent = str
            isEditableText = true
        }
    }
}
