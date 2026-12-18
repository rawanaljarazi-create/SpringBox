import Foundation

enum APTError: LocalizedError {
    case invalidURL
    case packagesNotFound(String)
    case downloadFailed(String)

    var errorDescription: String? {
        switch self {
        case .invalidURL: return "Invalid repository URL."
        case .packagesNotFound(let url): return "Could not locate Packages or Packages.gz at \(url)."
        case .downloadFailed(let msg): return "Download failed: \(msg)"
        }
    }
}

final class APTService {
    static let shared = APTService()

    private let session: URLSession

    private init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 20
        config.timeoutIntervalForResource = 60
        config.httpAdditionalHeaders = [
            "User-Agent": "Sileo/2.5.1 CoreFoundation/2048 Darwin/23.0.0",
            "X-Machine": "iPhone16,2",
            "X-Firmware": "17.5",
            "X-Unique-ID": "springbox-container-01",
            "Accept": "*/*",
        ]
        session = URLSession(configuration: config)
    }

    func normalizedBaseURL(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if !s.hasPrefix("http://") && !s.hasPrefix("https://") {
            s = "https://" + s
        }
        while s.hasSuffix("/") { s.removeLast() }
        return s
    }

    func fetchRepository(source: APTSource) async throws -> (repoName: String, packages: [APTPackage]) {
        let base = normalizedBaseURL(source.url)
        var repoName = source.name

        // 1. Try Release file for repo label/origin
        let releaseCandidates = [
            "\(base)/Release",
            "\(base)/dists/\(source.suite)/Release",
            "\(base)/dists/stable/Release",
        ]
        for candidate in releaseCandidates {
            if let url = URL(string: candidate),
               let (data, resp) = try? await session.data(from: url),
               let http = resp as? HTTPURLResponse,
               (200..<300).contains(http.statusCode),
               let text = String(data: data, encoding: .utf8) {
                if let label = extractHeader("Label", from: text) ?? extractHeader("Origin", from: text), !label.isEmpty {
                    repoName = label
                }
                break
            }
        }

        // 2. Try Packages.gz and Packages across flat and dists layouts
        let suite = source.suite.isEmpty ? "stable" : source.suite
        let comp = source.components.isEmpty ? "main" : source.components
        let packageCandidates: [(url: String, isGzip: Bool)] = [
            ("\(base)/Packages.gz", true),
            ("\(base)/Packages", false),
            ("\(base)/dists/\(suite)/\(comp)/binary-iphoneos-arm64/Packages.gz", true),
            ("\(base)/dists/\(suite)/\(comp)/binary-iphoneos-arm64/Packages", false),
            ("\(base)/dists/\(suite)/\(comp)/binary-iphoneos-arm/Packages.gz", true),
            ("\(base)/dists/\(suite)/\(comp)/binary-iphoneos-arm/Packages", false),
            ("\(base)/dists/stable/main/binary-iphoneos-arm64/Packages.gz", true),
        ]

        var rawPackagesText: String?
        for cand in packageCandidates {
            guard let url = URL(string: cand.url) else { continue }
            guard let (data, resp) = try? await session.data(from: url),
                  let http = resp as? HTTPURLResponse,
                  (200..<300).contains(http.statusCode),
                  !data.isEmpty else { continue }

            if cand.isGzip {
                if let unzipped = try? DebExtractor.gunzip(data),
                   let text = String(data: unzipped, encoding: .utf8) ?? String(data: unzipped, encoding: .isoLatin1),
                   text.contains("Package:") {
                    rawPackagesText = text
                    break
                }
            } else {
                if let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1),
                   text.contains("Package:") {
                    rawPackagesText = text
                    break
                }
            }
        }

        guard let text = rawPackagesText else {
            throw APTError.packagesNotFound(base)
        }

        let packages = parsePackagesFile(text, sourceURL: base, sourceName: repoName)
        return (repoName, packages)
    }

    func downloadDeb(for package: APTPackage, to destURL: URL) async throws {
        guard let filename = package.filename, !filename.isEmpty else {
            throw APTError.downloadFailed("Package has no Filename field.")
        }
        let base = normalizedBaseURL(package.sourceURL)
        let cleanFile = filename.hasPrefix("/") ? String(filename.dropFirst()) : filename
        let fullURLString = filename.hasPrefix("http://") || filename.hasPrefix("https://")
            ? filename
            : "\(base)/\(cleanFile)"

        guard let url = URL(string: fullURLString) else {
            throw APTError.invalidURL
        }
        let (data, resp) = try await session.data(from: url)
        guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            let code = (resp as? HTTPURLResponse)?.statusCode ?? -1
            throw APTError.downloadFailed("HTTP \(code) for \(fullURLString)")
        }
        try data.write(to: destURL, options: .atomic)
    }

    private func extractHeader(_ key: String, from text: String) -> String? {
        for line in text.components(separatedBy: .newlines) {
            if line.lowercased().hasPrefix(key.lowercased() + ":") {
                return line.dropFirst(key.count + 1).trimmingCharacters(in: .whitespaces)
            }
        }
        return nil
    }

    private func parsePackagesFile(_ text: String, sourceURL: String, sourceName: String) -> [APTPackage] {
        var byId: [String: APTPackage] = [:]
        let stanzas = text.components(separatedBy: "\n\n")

        for stanza in stanzas {
            let trimmed = stanza.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty { continue }

            var fields: [String: String] = [:]
            var lastKey: String?
            for line in trimmed.components(separatedBy: .newlines) {
                if line.hasPrefix(" ") || line.hasPrefix("\t") {
                    if let k = lastKey {
                        fields[k] = (fields[k] ?? "") + "\n" + line.trimmingCharacters(in: .whitespaces)
                    }
                } else if let idx = line.firstIndex(of: ":") {
                    let key = String(line[..<idx]).trimmingCharacters(in: .whitespaces).lowercased()
                    let val = String(line[line.index(after: idx)...]).trimmingCharacters(in: .whitespaces)
                    fields[key] = val
                    lastKey = key
                }
            }

            guard let pkgId = fields["package"], !pkgId.isEmpty else { continue }
            let name = fields["name"] ?? pkgId
            let version = fields["version"] ?? "1.0"
            let author = fields["author"] ?? fields["maintainer"] ?? "Unknown"
            let maintainer = fields["maintainer"] ?? author
            let section = fields["section"] ?? "Tweaks"
            let desc = fields["description"] ?? "No description provided."
            let icon = fields["icon"]
            let filename = fields["filename"]
            let size = Int64(fields["size"] ?? "0") ?? 0
            let depends = fields["depends"]
            let arch = fields["architecture"] ?? "iphoneos-arm64"

            let pkg = APTPackage(
                packageId: pkgId,
                name: name,
                version: version,
                author: author,
                maintainer: maintainer,
                section: section,
                description: desc,
                iconURL: icon,
                filename: filename,
                size: size,
                depends: depends,
                architecture: arch,
                sourceURL: sourceURL,
                sourceName: sourceName,
                isBuiltIn: false,
                builtInKind: nil,
                iconSystemName: nil,
                accentHex: nil
            )
            byId[pkgId] = pkg
        }

        return Array(byId.values).sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
}
