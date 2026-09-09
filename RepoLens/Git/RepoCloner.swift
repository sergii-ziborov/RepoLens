import Foundation
import ZIPFoundation

enum RepoCloner {
    static func clone(
        parsed: ParsedGitURL,
        destination: URL,
        token: String?,
        onProgress: (@Sendable (String) -> Void)? = nil
    ) async throws -> (root: URL, remote: RemoteRepo) {
        onProgress?("Reading \(parsed.host)…")
        let remote = try await GitHostClient.metadata(for: parsed, token: token)
        let branch = parsed.branch ?? remote.defaultBranch
        guard let archiveURL = GitHostClient.archiveURL(for: parsed, branch: branch) else {
            throw GitHostError.missingArchive
        }
        onProgress?("Downloading \(remote.owner)/\(remote.name)@\(branch)…")
        let data = try await GitHostClient.downloadArchive(
            url: archiveURL,
            token: token,
            gitlab: parsed.kind == .gitlab
        )
        onProgress?("Unpacking archive…")
        try unpack(data: data, destination: destination)
        return (destination, remote)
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
