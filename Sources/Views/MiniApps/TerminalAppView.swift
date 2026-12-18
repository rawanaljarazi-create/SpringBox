import SwiftUI

struct TerminalAppView: View {
    @EnvironmentObject var sb: SpringBoardState
    @EnvironmentObject var sileo: SileoStore

    @State private var cwd: URL = ContainerManager.shared.jbRootURL
    @State private var inputText: String = ""
    @State private var lines: [String] = [
        "SpringBox NewTerm v1.0 (rootless /var/jb)",
        "Type 'help' for available commands.",
        ""
    ]

    private var rootURL: URL { ContainerManager.shared.jbRootURL }

    private var promptPath: String {
        let rel = cwd.path.replacingOccurrences(of: rootURL.path, with: "")
        return rel.isEmpty ? "/var/jb" : "/var/jb\(rel)"
    }

    var body: some View {
        VStack(spacing: 0) {
            // Top Bar
            HStack {
                Text("mobile@SpringBox:\(promptPath)")
                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                    .foregroundColor(Color(hex: "2CB1BC"))
                    .lineLimit(1)
                Spacer()
                Button("Close") {
                    sb.activeApp = nil
                }
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.white.opacity(0.8))
            }
            .padding(.horizontal, 16)
            .padding(.top, 52)
            .padding(.bottom, 10)
            .background(Color(hex: "111116"))

            // Output Scroll
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 3) {
                        ForEach(Array(lines.enumerated()), id: \.offset) { idx, line in
                            Text(line)
                                .font(.system(size: 13, design: .monospaced))
                                .foregroundColor(line.hasPrefix("mobile@") ? Color(hex: "2CB1BC") : .green.opacity(0.92))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .id(idx)
                        }
                    }
                    .padding(14)
                }
                .onChange(of: lines.count) { _, _ in
                    if let last = lines.indices.last {
                        proxy.scrollTo(last, anchor: .bottom)
                    }
                }
            }
            .background(Color.black)

            // Input bar
            HStack(spacing: 8) {
                Text("$")
                    .font(.system(size: 15, weight: .bold, design: .monospaced))
                    .foregroundColor(Color(hex: "2CB1BC"))
                TextField("Enter command...", text: $inputText)
                    .font(.system(size: 14, design: .monospaced))
                    .foregroundColor(.white)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled(true)
                    .onSubmit { runCommand() }
                Button("Run") { runCommand() }
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(.black)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Color(hex: "2CB1BC"))
                    .clipShape(Capsule())
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .padding(.bottom, 26)
            .background(Color(hex: "111116"))
        }
        .ignoresSafeArea()
    }

    private func runCommand() {
        let raw = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        inputText = ""
        guard !raw.isEmpty else { return }

        lines.append("mobile@SpringBox:\(promptPath)$ \(raw)")
        let parts = raw.split(separator: " ").map(String.init)
        let cmd = parts[0].lowercased()
        let args = Array(parts.dropFirst())
        let fm = FileManager.default

        switch cmd {
        case "help":
            lines.append("Commands: ls, cd <dir>, pwd, cat <file>, mkdir <dir>, rm <path>, dpkg -l, apt list, uname -a, whoami, respring, clear")

        case "clear":
            lines = []

        case "pwd":
            lines.append(promptPath)

        case "whoami":
            lines.append("mobile (sandboxed uid=501)")

        case "uname":
            lines.append("Darwin SpringBox 23.5.0 arm64 iPhone16,2 Virtual-SpringBoard")

        case "ls":
            let target = args.first.map { resolvePath($0) } ?? cwd
            if let contents = try? fm.contentsOfDirectory(at: target, includingPropertiesForKeys: [.isDirectoryKey]) {
                let sorted = contents.sorted { $0.lastPathComponent < $1.lastPathComponent }
                if sorted.isEmpty {
                    lines.append("(empty)")
                } else {
                    for u in sorted {
                        let isDir = (try? u.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
                        lines.append(isDir ? "\(u.lastPathComponent)/" : u.lastPathComponent)
                    }
                }
            } else {
                lines.append("ls: cannot access '\(args.first ?? "")'")
            }

        case "cd":
            guard let destArg = args.first else {
                cwd = rootURL
                return
            }
            let target = resolvePath(destArg)
            var isDir: ObjCBool = false
            if fm.fileExists(atPath: target.path, isDirectory: &isDir), isDir.boolValue, target.path.hasPrefix(rootURL.path) {
                cwd = target
            } else {
                lines.append("cd: no such directory in /var/jb: \(destArg)")
            }

        case "cat":
            guard let fileArg = args.first else {
                lines.append("usage: cat <file>")
                return
            }
            let target = resolvePath(fileArg)
            if let text = try? String(contentsOf: target, encoding: .utf8) {
                for l in text.prefix(2000).components(separatedBy: .newlines) {
                    lines.append(l)
                }
            } else {
                lines.append("cat: cannot read \(fileArg)")
            }

        case "mkdir":
            guard let name = args.first else { lines.append("usage: mkdir <dir>"); return }
            let target = resolvePath(name)
            try? fm.createDirectory(at: target, withIntermediateDirectories: true)
            lines.append("created \(name)")

        case "rm":
            guard let name = args.first else { lines.append("usage: rm <path>"); return }
            let target = resolvePath(name)
            if target.path != rootURL.path && target.path.hasPrefix(rootURL.path) {
                do {
                    try fm.removeItem(at: target)
                    lines.append("removed \(name)")
                } catch {
                    lines.append("rm: \(error.localizedDescription)")
                }
            } else {
                lines.append("rm: refused to remove root")
            }

        case "dpkg":
            let pkgs = sb.installedPackages.values.sorted { $0.packageId < $1.packageId }
            lines.append("Desired=Unknown/Install/Remove")
            for p in pkgs {
                lines.append("ii  \(p.packageId)  \(p.version)  \(p.name)")
            }

        case "apt":
            lines.append("Sources: \(sileo.sources.count) • Available packages: \(sileo.allPackages.count)")
            for s in sileo.sources {
                lines.append(" - \(s.name) (\(s.url)) [\(s.isBuiltIn ? sileo.builtInPackages.count : s.packageCount) pkgs]")
            }

        case "respring":
            lines.append("Restarting SpringBoard...")
            sb.respring()

        default:
            lines.append("sh: \(cmd): command not found (try 'help')")
        }
    }

    private func resolvePath(_ path: String) -> URL {
        if path == "/" || path == "/var/jb" || path == "~" {
            return rootURL
        }
        if path == ".." {
            let parent = cwd.deletingLastPathComponent()
            return parent.path.hasPrefix(rootURL.path) ? parent : rootURL
        }
        if path.hasPrefix("/var/jb/") {
            let rel = String(path.dropFirst("/var/jb/".count))
            return rootURL.appendingPathComponent(rel).standardized
        }
        return cwd.appendingPathComponent(path).standardized
    }
}
