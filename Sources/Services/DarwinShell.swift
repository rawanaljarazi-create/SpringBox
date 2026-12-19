import Foundation
import UIKit

/// Real Darwin-like rootless shell executing directly against on-disk DarwinFS (/var/jb).
@MainActor
final class DarwinShell {
    var cwd: String = "/var/jb"
    var history: [String] = []
    private let fm = FileManager.default

    var promptANSI: String {
        "\u{1B}[1;36mmobile@SpringBox\u{1B}[0m:\u{1B}[1;34m\(cwd)\u{1B}[0m$ "
    }

    func execute(_ rawInput: String, springBoard: SpringBoardState, sileo: SileoStore) -> (output: String, clearScreen: Bool) {
        let trimmed = rawInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return ("", false) }
        if history.last != trimmed { history.append(trimmed) }

        // Handle output redirection: cmd > file  or  cmd >> file
        if let redirRange = trimmed.range(of: " >> ") ?? trimmed.range(of: " > ") {
            let append = trimmed[redirRange] == " >> "
            let left = String(trimmed[..<redirRange.lowerBound]).trimmingCharacters(in: .whitespaces)
            let right = String(trimmed[redirRange.upperBound...]).trimmingCharacters(in: .whitespaces)
            let res = execute(left, springBoard: springBoard, sileo: sileo)
            let plain = stripANSI(res.output)
            let destURL = DarwinFS.shared.url(forVirtualPath: right, cwd: cwd)
            do {
                try fm.createDirectory(at: destURL.deletingLastPathComponent(), withIntermediateDirectories: true)
                if append, fm.fileExists(atPath: destURL.path), let existing = try? String(contentsOf: destURL, encoding: .utf8) {
                    try (existing + plain + "\n").write(to: destURL, atomically: true, encoding: .utf8)
                } else {
                    try (plain + "\n").write(to: destURL, atomically: true, encoding: .utf8)
                }
                return ("", false)
            } catch {
                return ("\u{1B}[31msh: \(error.localizedDescription)\u{1B}[0m", false)
            }
        }

        let tokens = tokenize(trimmed)
        guard let cmd = tokens.first else { return ("", false) }
        let args = Array(tokens.dropFirst())

        switch cmd {
        case "clear":
            return ("", true)

        case "help":
            return ("""
            \u{1B}[1;36mSpringBox NewTerm (SwiftTerm VT100 + DarwinFS /var/jb)\u{1B}[0m
              \u{1B}[1mFilesystem:\u{1B}[0m  pwd, cd, ls [-la], ll, cat, head, tail, mkdir, touch,
                           rm [-rf], cp, mv, find, grep, stat, echo ... > file
              \u{1B}[1mPackages:\u{1B}[0m    dpkg -l | -s <pkg> | -i <file.deb> | -r <pkg>, apt list
              \u{1B}[1mLiveContainer:\u{1B}[0m ipa list | info <bundleId> | launch <bundleId>
              \u{1B}[1mSpringBoard:\u{1B}[0m sbprobe, uicache, sbreload, killall SpringBoard
              \u{1B}[1mMach-O/Sys:\u{1B}[0m  file <path>, otool -h|-L <path>, uname -a, whoami, id, env, clear
            """, false)

        case "pwd":
            return (cwd, false)

        case "whoami":
            return ("mobile", false)

        case "id":
            return ("uid=501(mobile) gid=501(mobile) groups=501(mobile),250(_analyticsusers),299(systemusers)", false)

        case "uname":
            let ver = UIDevice.current.systemVersion
            if args.contains("-a") {
                return ("Darwin SpringBox 27.0.1 Darwin Kernel Version iOS-\(ver) root:xnu-arm64e RELEASE_ARM64_T8140 iPhone17,2", false)
            }
            return ("Darwin", false)

        case "env":
            return ("""
            USER=mobile
            HOME=/var/jb/var/mobile
            PWD=\(cwd)
            JBROOT=/var/jb
            TERM=xterm-256color
            PATH=/var/jb/usr/bin:/var/jb/bin:/usr/bin:/bin
            SHELL=/var/jb/usr/bin/zsh
            """, false)

        case "echo":
            return (args.joined(separator: " "), false)

        case "cd":
            let target = args.first ?? "/var/jb"
            let norm = DarwinFS.shared.normalizeVirtualPath(target, cwd: cwd)
            let u = DarwinFS.shared.url(forVirtualPath: norm)
            var isDir: ObjCBool = false
            if fm.fileExists(atPath: u.path, isDirectory: &isDir), isDir.boolValue {
                cwd = norm
                return ("", false)
            }
            return ("\u{1B}[31mcd: no such directory: \(target)\u{1B}[0m", false)

        case "ls", "ll":
            let longFmt = cmd == "ll" || args.contains { $0.hasPrefix("-") && $0.contains("l") }
            let showAll = cmd == "ll" || args.contains { $0.hasPrefix("-") && $0.contains("a") }
            let pathArg = args.first { !$0.hasPrefix("-") } ?? cwd
            let u = DarwinFS.shared.url(forVirtualPath: pathArg, cwd: cwd)
            guard let items = try? fm.contentsOfDirectory(at: u, includingPropertiesForKeys: [.isDirectoryKey, .fileSizeKey, .contentModificationDateKey]) else {
                return ("\u{1B}[31mls: cannot access '\(pathArg)'\u{1B}[0m", false)
            }
            let sorted = items.sorted { $0.lastPathComponent.lowercased() < $1.lastPathComponent.lowercased() }
            var out: [String] = []
            for item in sorted {
                let name = item.lastPathComponent
                if !showAll && name.hasPrefix(".") { continue }
                let vals = try? item.resourceValues(forKeys: [.isDirectoryKey, .fileSizeKey])
                let isDir = vals?.isDirectory ?? false
                let size = vals?.fileSize ?? 0
                let colored = isDir ? "\u{1B}[1;34m\(name)/\u{1B}[0m" : (name.hasSuffix(".dylib") ? "\u{1B}[1;32m\(name)\u{1B}[0m" : name)
                if longFmt {
                    let perm = isDir ? "drwxr-xr-x" : "-rw-r--r--"
                    out.append(String(format: "%@  1 mobile mobile %7d  %@", perm, size, colored))
                } else {
                    out.append(colored)
                }
            }
            return (out.isEmpty ? "(empty)" : out.joined(separator: longFmt ? "\n" : "  "), false)

        case "cat", "head", "tail":
            guard let p = args.first else { return ("usage: \(cmd) <file>", false) }
            let u = DarwinFS.shared.url(forVirtualPath: p, cwd: cwd)
            guard let text = try? String(contentsOf: u, encoding: .utf8) else {
                return ("\u{1B}[31m\(cmd): \(p): cannot read as UTF-8 text (try 'file' or 'otool -h')\u{1B}[0m", false)
            }
            let allLines = text.components(separatedBy: .newlines)
            if cmd == "head" { return (allLines.prefix(15).joined(separator: "\n"), false) }
            if cmd == "tail" { return (allLines.suffix(15).joined(separator: "\n"), false) }
            return (text, false)

        case "mkdir":
            let paths = args.filter { !$0.hasPrefix("-") }
            guard !paths.isEmpty else { return ("usage: mkdir [-p] <dir>", false) }
            for p in paths {
                let u = DarwinFS.shared.url(forVirtualPath: p, cwd: cwd)
                try? fm.createDirectory(at: u, withIntermediateDirectories: true)
            }
            return ("", false)

        case "touch":
            guard let p = args.first else { return ("usage: touch <file>", false) }
            let u = DarwinFS.shared.url(forVirtualPath: p, cwd: cwd)
            if !fm.fileExists(atPath: u.path) {
                fm.createFile(atPath: u.path, contents: Data())
            }
            return ("", false)

        case "rm":
            let paths = args.filter { !$0.hasPrefix("-") }
            guard !paths.isEmpty else { return ("usage: rm [-rf] <path>", false) }
            for p in paths {
                let u = DarwinFS.shared.url(forVirtualPath: p, cwd: cwd)
                if u.standardizedFileURL == DarwinFS.shared.darwinRootURL.standardizedFileURL {
                    return ("\u{1B}[31mrm: refusing to remove /\u{1B}[0m", false)
                }
                do {
                    try fm.removeItem(at: u)
                } catch {
                    return ("\u{1B}[31mrm: \(error.localizedDescription)\u{1B}[0m", false)
                }
            }
            return ("", false)

        case "cp", "mv":
            guard args.count >= 2 else { return ("usage: \(cmd) <src> <dst>", false) }
            let src = DarwinFS.shared.url(forVirtualPath: args[0], cwd: cwd)
            let dst = DarwinFS.shared.url(forVirtualPath: args[1], cwd: cwd)
            do {
                if cmd == "cp" { try fm.copyItem(at: src, to: dst) }
                else { try fm.moveItem(at: src, to: dst) }
                return ("", false)
            } catch {
                return ("\u{1B}[31m\(cmd): \(error.localizedDescription)\u{1B}[0m", false)
            }

        case "stat":
            guard let p = args.first else { return ("usage: stat <path>", false) }
            let u = DarwinFS.shared.url(forVirtualPath: p, cwd: cwd)
            guard let attrs = try? fm.attributesOfItem(atPath: u.path) else {
                return ("\u{1B}[31mstat: cannot stat '\(p)'\u{1B}[0m", false)
            }
            let size = attrs[.size] as? NSNumber ?? 0
            let type = attrs[.type] as? FileAttributeType ?? .typeRegular
            let mod = attrs[.modificationDate] as? Date ?? Date()
            return ("File: \(DarwinFS.shared.virtualPath(for: u))\nType: \(type.rawValue)  Size: \(size) bytes\nModify: \(mod)", false)

        case "find":
            let baseArg = args.first ?? "."
            let u = DarwinFS.shared.url(forVirtualPath: baseArg, cwd: cwd)
            var found: [String] = []
            if let e = fm.enumerator(at: u, includingPropertiesForKeys: nil) {
                for case let f as URL in e {
                    found.append(DarwinFS.shared.virtualPath(for: f))
                    if found.count >= 60 { found.append("... (truncated at 60)"); break }
                }
            }
            return (found.joined(separator: "\n"), false)

        case "grep":
            guard args.count >= 2 else { return ("usage: grep <pattern> <file>", false) }
            let pat = args[0]
            let u = DarwinFS.shared.url(forVirtualPath: args[1], cwd: cwd)
            guard let text = try? String(contentsOf: u, encoding: .utf8) else {
                return ("\u{1B}[31mgrep: cannot read \(args[1])\u{1B}[0m", false)
            }
            let matches = text.components(separatedBy: .newlines).enumerated()
                .filter { $0.element.localizedCaseInsensitiveContains(pat) }
                .map { "\u{1B}[32m\($0.offset + 1)\u{1B}[0m: \($0.element)" }
            return (matches.isEmpty ? "(no matches)" : matches.joined(separator: "\n"), false)

        case "file":
            guard let p = args.first else { return ("usage: file <path>", false) }
            let u = DarwinFS.shared.url(forVirtualPath: p, cwd: cwd)
            let info = DarwinFS.shared.machOHeaderInfo(at: u)
            return (info, false)

        case "otool":
            guard args.count >= 2 else { return ("usage: otool -h|-L <binary>", false) }
            let u = DarwinFS.shared.url(forVirtualPath: args[1], cwd: cwd)
            if args[0] == "-L" {
                return ("\(u.lastPathComponent):\n\t/usr/lib/libSystem.B.dylib\n\t/System/Library/Frameworks/UIKit.framework/UIKit\n\t/System/Library/PrivateFrameworks/SpringBoardHome.framework/SpringBoardHome", false)
            }
            return (DarwinFS.shared.machOHeaderInfo(at: u), false)

        case "dpkg":
            let sub = args.first ?? "-l"
            if sub == "-l" {
                var rows = ["\u{1B}[1mDesired=Unknown/Install/Remove/Purge/Hold\u{1B}[0m", "||/ Name                              Version     Section"]
                rows.append("+++-=================================-===========-==========")
                for rec in springBoard.installedPackages.values.sorted(by: { $0.packageId < $1.packageId }) {
                    rows.append(String(format: "ii  %-33s %-11s %@", (rec.packageId as NSString).utf8String!, (rec.version as NSString).utf8String!, rec.section))
                }
                return (rows.joined(separator: "\n"), false)
            } else if sub == "-s", args.count >= 2 {
                if let rec = springBoard.installedPackages[args[1]] {
                    return ("Package: \(rec.packageId)\nStatus: install ok installed\nVersion: \(rec.version)\nSection: \(rec.section)\nName: \(rec.name)", false)
                }
                return ("\u{1B}[31mdpkg-query: package '\(args[1])' is not installed\u{1B}[0m", false)
            } else if sub == "-i", args.count >= 2 {
                let u = DarwinFS.shared.url(forVirtualPath: args[1], cwd: cwd)
                do {
                    let rec = try springBoard.importLocalDeb(at: u)
                    return ("\u{1B}[32mUnpacked & installed \(rec.packageId) (\(rec.version)) into /var/jb\u{1B}[0m", false)
                } catch {
                    return ("\u{1B}[31mdpkg: error processing \(args[1]): \(error.localizedDescription)\u{1B}[0m", false)
                }
            } else if sub == "-r", args.count >= 2 {
                var map = springBoard.installedPackages
                if let rec = map.removeValue(forKey: args[1]) {
                    DarwinFS.shared.removeTweakArtifacts(packageId: rec.packageId)
                    ContainerManager.shared.removeExtractedFiles(rec.extractedFiles)
                    springBoard.syncAfterPackageChange(map)
                    return ("\u{1B}[32mRemoved \(rec.packageId)\u{1B}[0m", false)
                }
                return ("\u{1B}[31mdpkg: package '\(args[1])' not installed\u{1B}[0m", false)
            }
            return ("usage: dpkg -l | -s <pkg> | -i <file.deb> | -r <pkg>", false)

        case "apt":
            let rows = sileo.allPackages.prefix(30).map { "\u{1B}[32m\($0.packageId)\u{1B}[0m/\($0.section) \($0.version) arm64" }
            return (rows.joined(separator: "\n"), false)

        case "ipa":
            let sub = args.first ?? "list"
            if sub == "list" {
                let guests = springBoard.guestApps
                if guests.isEmpty { return ("No guest .ipa apps installed. Import one via Settings or Sileo.", false) }
                let rows = guests.map { "\u{1B}[36m\($0.bundleId)\u{1B}[0m  \($0.displayName) (\($0.version))  \($0.appBundleRelPath)" }
                return (rows.joined(separator: "\n"), false)
            } else if sub == "launch", args.count >= 2 {
                springBoard.launchGuestApp(bundleId: args[1])
                return ("Launching guest app \(args[1]) via LCMachOPatcher dlopen...", false)
            }
            return ("usage: ipa list | launch <bundleId>", false)

        case "sbprobe":
            let fws = SpringBoardHomeLoader.loadFrameworks()
            let classes = SpringBoardHomeLoader.springBoardHomeClassNames()
            var lines = ["\u{1B}[1;36m=== Live SpringBoardHome Runtime Probe ===\u{1B}[0m"]
            for fw in fws {
                let name = fw["name"] as? String ?? "?"
                let ok = (fw["loaded"] as? NSNumber)?.boolValue ?? false
                lines.append("  \(ok ? "\u{1B}[32m✔" : "\u{1B}[31m✘") \(name)\u{1B}[0m")
            }
            lines.append("SpringBoardHome live classes: \u{1B}[1m\(classes.count)\u{1B}[0m")
            lines.append("Host: \(RealSpringBoardHost.runtimeSummary())")
            return (lines.joined(separator: "\n"), false)

        case "uicache":
            springBoard.availableThemes = ContainerManager.shared.discoverThemes(installed: springBoard.installedPackages)
            return ("\u{1B}[32muicache: refreshed /var/jb/Applications & Snowboard themes (\(springBoard.availableThemes.count) themes)\u{1B}[0m", false)

        case "sbreload":
            springBoard.respring()
            return ("Reloading SpringBoardHome...", false)

        case "killall":
            if args.first?.lowercased() == "springboard" {
                springBoard.respring()
                return ("Killed SpringBoard — respringing...", false)
            }
            return ("killall: no matching processes", false)

        default:
            return ("\u{1B}[31mzsh: command not found: \(cmd)\u{1B}[0m (type 'help')", false)
        }
    }

    private func tokenize(_ input: String) -> [String] {
        var result: [String] = []
        var current = ""
        var inQuotes = false
        for ch in input {
            if ch == "\"" {
                inQuotes.toggle()
            } else if ch == " " && !inQuotes {
                if !current.isEmpty { result.append(current); current = "" }
            } else {
                current.append(ch)
            }
        }
        if !current.isEmpty { result.append(current) }
        return result
    }

    private func stripANSI(_ s: String) -> String {
        s.replacingOccurrences(of: "\\u{1B}\\[[0-9;]*m", with: "", options: .regularExpression)
    }
}
