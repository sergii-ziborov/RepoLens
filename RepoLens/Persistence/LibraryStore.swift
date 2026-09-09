import Foundation

struct LibraryStore {
    let root: URL

    init(root: URL? = nil) {
        if let root {
            self.root = root
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            self.root = appSupport.appendingPathComponent("RepoLens", isDirectory: true)
        }
        try? FileManager.default.createDirectory(at: self.root, withIntermediateDirectories: true)
    }

    var catalogURL: URL { root.appendingPathComponent("library.json") }

    func reposRoot() -> URL {
        let url = root.appendingPathComponent("Repos", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    func repoDirectory(for id: UUID) -> URL {
        reposRoot().appendingPathComponent(id.uuidString, isDirectory: true)
    }

    func graphURL(for id: UUID) -> URL {
        repoDirectory(for: id).appendingPathComponent("graph.json")
    }

    func sourceRoot(for id: UUID) -> URL {
        repoDirectory(for: id).appendingPathComponent("source", isDirectory: true)
    }

    func loadCatalog() -> [LibraryItem] {
        guard let data = try? Data(contentsOf: catalogURL) else { return [] }
        return (try? JSONDecoder().decode([LibraryItem].self, from: data)) ?? []
    }

    func saveCatalog(_ items: [LibraryItem]) throws {
        let data = try JSONEncoder().encode(items)
        try data.write(to: catalogURL, options: [.atomic])
    }

    func saveGraph(_ graph: RepoGraph, for id: UUID) throws {
        try FileManager.default.createDirectory(at: repoDirectory(for: id), withIntermediateDirectories: true)
        let data = try GraphJSONCodec.encode(graph)
        try data.write(to: graphURL(for: id), options: [.atomic])
    }

    func loadGraph(for id: UUID) -> RepoGraph? {
        guard let data = try? Data(contentsOf: graphURL(for: id)) else { return nil }
        return try? GraphJSONCodec.decode(data)
    }

    func delete(id: UUID) throws {
        let url = repoDirectory(for: id)
        if FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.removeItem(at: url)
        }
    }

    func readSource(file relativePath: String, around location: String?, for id: UUID, window: Int = 18) -> String? {
        let url = sourceRoot(for: id).appendingPathComponent(relativePath)
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
        let center = Int(location?.drop(while: { !$0.isNumber }) ?? "1") ?? 1
        let start = max(center - window, 1)
        let end = min(center + window, lines.count)
        return lines.enumerated()
            .filter { $0.offset + 1 >= start && $0.offset + 1 <= end }
            .map { String(format: "%4d  %@", $0.offset + 1, String($0.element)) }
            .joined(separator: "\n")
    }

    func storageBytes() -> Int64 {
        directorySize(root)
    }

    private func directorySize(_ url: URL) -> Int64 {
        let enumerator = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.fileSizeKey])
        var total: Int64 = 0
        while let file = enumerator?.nextObject() as? URL {
            let size = (try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            total += Int64(size)
        }
        return total
    }
}
