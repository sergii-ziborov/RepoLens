import Foundation
import ZIPFoundation

enum RepoCloner {
    struct Checkout: Sendable {
        let remote: RemoteRepo
        let revision: String?
    }

    static func clone(parsed: ParsedGitURL, destination: URL, token: String?) async throws -> Checkout {
        let githubToken = parsed.kind == .github ? token : nil
        var remote = try await GitHostClient.metadata(for: parsed, token: githubToken)
        try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let archive = parsed.archiveURL {
            let data = try await GitHostClient.downloadArchive(url: archive)
            try unpack(data: data, destination: destination)
            remote.webURL = archive.absoluteString
            return Checkout(remote: remote, revision: nil)
        }
        let cloneURL = remote.cloneURL
        let result = try await Task.detached(priority: .userInitiated) {
            try cloneHTTPS(cloneURL, to: destination, branch: parsed.branch ?? "", token: githubToken ?? "")
        }.value
        remote.defaultBranch = result.branch ?? remote.defaultBranch
        return Checkout(remote: remote, revision: result.revision)
    }

    private struct GitResult: Decodable {
        let branch: String?
        let revision: String?
        let error: String?
    }

    private static func cloneHTTPS(_ url: String, to destination: URL, branch: String, token: String) throws -> GitResult {
        guard let pointer = weavatrix_device_clone(url, destination.path, branch, token) else {
            throw WeavatrixEngineError.engineFailed("Git returned no result.")
        }
        defer { weavatrix_device_free(pointer) }
        let result = try JSONDecoder().decode(GitResult.self, from: Data(String(cString: pointer).utf8))
        if let error = result.error { throw WeavatrixEngineError.engineFailed(error) }
        return result
    }

    static func importZip(from zipURL: URL, destination: URL) throws {
        let data = try Data(contentsOf: zipURL)
        try unpack(data: data, destination: destination)
    }

    static func unpack(data: Data, destination: URL) throws {
        let fm = FileManager.default
        if fm.fileExists(atPath: destination.path) {
            try fm.removeItem(at: destination)
        }
        try fm.createDirectory(at: destination, withIntermediateDirectories: true)

        let tempZip = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".zip")
        try data.write(to: tempZip)
        defer { try? fm.removeItem(at: tempZip) }

        let extractRoot = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: extractRoot, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: extractRoot) }

        try FileManager.default.unzipItem(at: tempZip, to: extractRoot)

        let inner = try firstMeaningfulRoot(in: extractRoot)
        let contents = try fm.contentsOfDirectory(at: inner, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
        for item in contents {
            try fm.moveItem(at: item, to: destination.appendingPathComponent(item.lastPathComponent))
        }
        // Keep hidden files that matter (.gitignore) if present at inner root.
        let hidden = try fm.contentsOfDirectory(at: inner, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix(".") && $0.lastPathComponent != ".git" }
        for item in hidden {
            let target = destination.appendingPathComponent(item.lastPathComponent)
            if !fm.fileExists(atPath: target.path) {
                try? fm.moveItem(at: item, to: target)
            }
        }
    }

    private static func firstMeaningfulRoot(in extractRoot: URL) throws -> URL {
        let fm = FileManager.default
        let children = try fm.contentsOfDirectory(at: extractRoot, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles])
        if children.count == 1, (try children[0].resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
            return children[0]
        }
        return extractRoot
    }
}

@_silgen_name("weavatrix_device_clone")
private func weavatrix_device_clone(
    _ remote: UnsafePointer<CChar>, _ destination: UnsafePointer<CChar>,
    _ branch: UnsafePointer<CChar>, _ token: UnsafePointer<CChar>
) -> UnsafeMutablePointer<CChar>?
