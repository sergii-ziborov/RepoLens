import Foundation

struct ScannedFile: Sendable {
    var relativePath: String
    var language: SourceLanguage
    var source: String
}

struct ScanResult: Sendable {
    var files: [ScannedFile]
    var skippedBinaryOrHuge: Int
    var truncated: Bool
}

enum RepoScanner {
    static let maxFileBytes = 750_000
    static let maxFiles = 4_000

    static func scan(root: URL) throws -> ScanResult {
        var files: [ScannedFile] = []
        var skipped = 0
        let enumerator = FileManager.default.enumerator(
            at: root,
            includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey, .isDirectoryKey],
            options: [.skipsHiddenFiles]
        )

        while let url = enumerator?.nextObject() as? URL {
            let values = try url.resourceValues(forKeys: [.isDirectoryKey, .isRegularFileKey, .fileSizeKey])
            if values.isDirectory == true {
                if ScanSkip.shouldSkip(directoryName: url.lastPathComponent) {
                    enumerator?.skipDescendants()
                }
                continue
            }
            guard values.isRegularFile == true else { continue }
            if ScanSkip.shouldSkip(fileName: url.lastPathComponent) {
                skipped += 1
                continue
            }
            let size = values.fileSize ?? 0
            if size > maxFileBytes {
                skipped += 1
                continue
            }
            let relative = url.path.replacingOccurrences(of: root.path + "/", with: "")
            if relative.hasPrefix(".") { continue }
            guard let data = try? Data(contentsOf: url, options: [.mappedIfSafe]) else {
                skipped += 1
                continue
            }
            if data.contains(0) {
                skipped += 1
                continue
            }
            guard let source = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
                skipped += 1
                continue
            }
            files.append(
                ScannedFile(
                    relativePath: relative.replacingOccurrences(of: "\\", with: "/"),
                    language: SourceLanguage.from(path: relative),
                    source: source
                )
            )
            if files.count >= maxFiles {
                return ScanResult(files: files, skippedBinaryOrHuge: skipped, truncated: true)
            }
        }

        files.sort { $0.relativePath < $1.relativePath }
        return ScanResult(files: files, skippedBinaryOrHuge: skipped, truncated: false)
    }
}
