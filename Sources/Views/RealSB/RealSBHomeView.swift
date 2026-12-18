import SwiftUI
import UIKit

/// Hosts the container view produced by the Objective-C SpringBoardHome runtime bridge.
struct SBHStageHostView: UIViewRepresentable {
    let stage: UIView?

    func makeUIView(context: Context) -> UIView {
        let host = UIView()
        host.backgroundColor = .clear
        host.clipsToBounds = true
        return host
    }

    func updateUIView(_ host: UIView, context: Context) {
        host.subviews.forEach { $0.removeFromSuperview() }
        guard let stage else { return }
        stage.translatesAutoresizingMaskIntoConstraints = false
        host.addSubview(stage)
        NSLayoutConstraint.activate([
            stage.leadingAnchor.constraint(equalTo: host.leadingAnchor),
            stage.trailingAnchor.constraint(equalTo: host.trailingAnchor),
            stage.topAnchor.constraint(equalTo: host.topAnchor),
            stage.bottomAnchor.constraint(equalTo: host.bottomAnchor),
        ])
    }
}

struct RealSBHomeView: View {
    @EnvironmentObject var sb: SpringBoardState

    @State private var frameworks: [[String: Any]] = []
    @State private var classes: [String] = []
    @State private var query = ""
    @State private var selectedClass: String? = nil
    @State private var stage: UIView? = nil
    @State private var trace: [String] = []
    @State private var editing = false
    @State private var copied = false
    @State private var stageHeight: CGFloat = 120

    private var filteredClasses: [String] {
        query.isEmpty ? classes : classes.filter { $0.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("Real SBHome Host")
                                .font(.headline)
                            Spacer()
                            Toggle("Wiggle", isOn: $editing)
                                .labelsHidden()
                            Text("Wiggle")
                                .font(.caption)
                        }
                        ZStack {
                            RoundedRectangle(cornerRadius: 22, style: .continuous)
                                .fill(LinearGradient(colors: [Color(hex: "1E3A5F"), Color(hex: "3B1E5F")], startPoint: .topLeading, endPoint: .bottomTrailing))
                            if stage == nil {
                                Text("No real SpringBoardHome view could be hosted.")
                                    .font(.footnote)
                                    .foregroundColor(.white.opacity(0.8))
                                    .multilineTextAlignment(.center)
                                    .padding()
                            }
                            SBHStageHostView(stage: stage)
                                .padding(6)
                        }
                        .frame(height: stageHeight)

                        Button {
                            rebuildStage()
                        } label: {
                            Label("Rebuild hosted stage", systemImage: "arrow.clockwise")
                        }
                        .font(.subheadline)

                        Text("Trace")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(.secondary)
                        Text(trace.isEmpty ? "—" : trace.joined(separator: "\n"))
                            .font(.system(size: 11, design: .monospaced))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.vertical, 4)
                }

                Section("Private frameworks (dlopen RTLD_NOW)") {
                    ForEach(Array(frameworks.enumerated()), id: \.offset) { _, fw in
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                Text(fw["name"] as? String ?? "?")
                                    .font(.subheadline.weight(.semibold))
                                Spacer()
                                let loaded = (fw["loaded"] as? NSNumber)?.boolValue ?? false
                                Text(loaded ? "loaded" : "failed")
                                    .font(.caption.weight(.bold))
                                    .foregroundColor(loaded ? .green : .red)
                            }
                            Text(fw["path"] as? String ?? "")
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundColor(.secondary)
                            if let img = fw["image"] as? String, !img.isEmpty {
                                Text("image: \(img)")
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundColor(.secondary)
                            }
                            if let err = fw["error"] as? String, !err.isEmpty {
                                Text("dlerror: \(err)")
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundColor(.red)
                            }
                        }
                    }
                }

                Section("SpringBoardHome classes (\(filteredClasses.count)/\(classes.count))") {
                    if classes.isEmpty {
                        Text("No SpringBoardHome classes are visible in this process.")
                            .font(.footnote)
                            .foregroundColor(.secondary)
                    }
                    ForEach(filteredClasses, id: \.self) { name in
                        Button {
                            selectedClass = name
                        } label: {
                            HStack {
                                Text(name)
                                    .font(.system(size: 13, design: .monospaced))
                                    .foregroundColor(.primary)
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                }
            }
            .searchable(text: $query, prompt: "Search classes")
            .navigationTitle("Real SB")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Close") { sb.activeApp = nil }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        UIPasteboard.general.string = SpringBoardHomeLoader.fullReport() + "\n\n== Hosted stage trace ==\n" + trace.joined(separator: "\n")
                        copied = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copied = false }
                    } label: {
                        Label(copied ? "Copied" : "Copy Report", systemImage: copied ? "checkmark" : "doc.on.doc")
                    }
                }
            }
            .sheet(item: Binding(get: { selectedClass.map { SBHClassSelection(name: $0) } }, set: { selectedClass = $0?.name })) { sel in
                SBHClassDetailView(name: sel.name)
            }
        }
        .onAppear {
            frameworks = SpringBoardHomeLoader.loadFrameworks() as? [[String: Any]] ?? []
            classes = SpringBoardHomeLoader.springBoardHomeClassNames()
            rebuildStage()
        }
        .onChange(of: editing) { _, _ in rebuildStage() }
    }

    private func rebuildStage() {
        let width = UIScreen.main.bounds.width - 64
        let result = SpringBoardHomeLoader.buildHostedStage(with: CGSize(width: width, height: 420), editing: editing)
        stage = result.stageView
        trace = result.trace
        let h = result.stageView?.frame.height ?? 120
        stageHeight = min(max(h + 12, 120), 520)
    }
}

private struct SBHClassSelection: Identifiable {
    let name: String
    var id: String { name }
}

struct SBHClassDetailView: View {
    let name: String
    @Environment(\.dismiss) private var dismiss
    @State private var info: [String: [String]] = [:]

    var body: some View {
        NavigationStack {
            List {
                Section("Class") {
                    Text(name).font(.system(.body, design: .monospaced))
                    Text("Found: \(info["found"]?.first ?? "?")")
                    Text("Superclass: \(info["superclass"]?.first ?? "")")
                    Text("Image: \(info["image"]?.first ?? "")")
                        .font(.system(size: 11, design: .monospaced))
                }
                detailSection("Methods", key: "methods")
                detailSection("Properties", key: "properties")
                detailSection("Ivars", key: "ivars")
            }
            .navigationTitle(name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        var lines = ["== \(name) =="]
                        for key in ["methods", "properties", "ivars"] {
                            lines.append("\(key):")
                            lines.append(contentsOf: (info[key] ?? []).map { "  \($0)" })
                        }
                        UIPasteboard.general.string = lines.joined(separator: "\n")
                    } label: {
                        Image(systemName: "doc.on.doc")
                    }
                }
            }
        }
        .onAppear {
            info = SpringBoardHomeLoader.inspectClassNamed(name) as? [String: [String]] ?? [:]
        }
    }

    @ViewBuilder
    private func detailSection(_ title: String, key: String) -> some View {
        let items = info[key] ?? []
        Section("\(title) (\(items.count))") {
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                Text(item)
                    .font(.system(size: 11, design: .monospaced))
                    .textSelection(.enabled)
            }
        }
    }
}
