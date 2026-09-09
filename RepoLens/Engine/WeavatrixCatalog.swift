import Foundation

struct WeavatrixCatalogEntry: Hashable, Sendable {
    var owner: String
    var name: String
    var url: String
    var note: String
    var core: Bool
}

enum WeavatrixCatalog {
    static let owner = "Weavatrix"

    static let entries: [WeavatrixCatalogEntry] = [
        .init(owner: owner, name: "weavatrix-rust", url: "https://github.com/Weavatrix/weavatrix-rust", note: "Protocol-independent Rust engine", core: true),
        .init(owner: owner, name: "weavatrix", url: "https://github.com/Weavatrix/weavatrix", note: "Native MCP product", core: true),
        .init(owner: owner, name: "weavatrix-graph", url: "https://github.com/Weavatrix/weavatrix-graph", note: "Evidence-carrying graph primitives", core: true),
        .init(owner: owner, name: "weavatrix-parse", url: "https://github.com/Weavatrix/weavatrix-parse", note: "Lossless tokenizer and extractor", core: true),
        .init(owner: owner, name: "weavatrix-scan", url: "https://github.com/Weavatrix/weavatrix-scan", note: "Ignore-aware repository scanner", core: true),
        .init(owner: owner, name: "weavatrix-git", url: "https://github.com/Weavatrix/weavatrix-git", note: "Bounded Git intelligence", core: true),
        .init(owner: owner, name: "weavatrix-js", url: "https://github.com/Weavatrix/weavatrix-js", note: "JavaScript compatibility engine", core: true),
        .init(owner: owner, name: "weavatrix-search", url: "https://github.com/Weavatrix/weavatrix-search", note: "Deterministic local search", core: false),
        .init(owner: owner, name: "weavatrix-clone", url: "https://github.com/Weavatrix/weavatrix-clone", note: "Type-1/2/3 clone detection", core: false),
        .init(owner: owner, name: "weavatrix-memory", url: "https://github.com/Weavatrix/weavatrix-memory", note: "Temporal repository memory", core: false),
        .init(owner: owner, name: "weavatrix-semantic", url: "https://github.com/Weavatrix/weavatrix-semantic", note: "Semantic linking", core: false),
        .init(owner: owner, name: "weavatrix-seo", url: "https://github.com/Weavatrix/weavatrix-seo", note: "Search evidence graph", core: false),
        .init(owner: owner, name: "weavatrix-refactor", url: "https://github.com/Weavatrix/weavatrix-refactor", note: "Transactional refactor MCP", core: false),
        .init(owner: owner, name: "weavatrix-online", url: "https://github.com/Weavatrix/weavatrix-online", note: "Network MCP connector", core: false),
        .init(owner: owner, name: "weavatrix-loom", url: "https://github.com/Weavatrix/weavatrix-loom", note: "Verified capability composition", core: false),
        .init(owner: owner, name: "weavatrix-lsp", url: "https://github.com/Weavatrix/weavatrix-lsp", note: "Tokio-free LSP client", core: false),
        .init(owner: owner, name: "weavatrix-edit", url: "https://github.com/Weavatrix/weavatrix-edit", note: "Unicode-safe edit plans", core: false),
        .init(owner: owner, name: "weavatrix-worktree", url: "https://github.com/Weavatrix/weavatrix-worktree", note: "Crash-recoverable worktrees", core: false),
        .init(owner: owner, name: "weavatrix-md", url: "https://github.com/Weavatrix/weavatrix-md", note: "Cross-repository integration map", core: false),
        .init(owner: owner, name: "weavatrix-quality", url: "https://github.com/Weavatrix/weavatrix-quality", note: "Spec-to-proof quality platform", core: false),
        .init(owner: owner, name: "weavatrix-site", url: "https://github.com/Weavatrix/weavatrix-site", note: "weavatrix.com", core: false),
        .init(owner: owner, name: "weavatrix-benchmarks", url: "https://github.com/Weavatrix/weavatrix-benchmarks", note: "Reproducible package benchmarks", core: false),
        .init(owner: owner, name: "weavatrix-rust-refactor", url: "https://github.com/Weavatrix/weavatrix-rust-refactor", note: "Rust refactor operations", core: false),
        .init(owner: owner, name: "weavatrix-refactor-js", url: "https://github.com/Weavatrix/weavatrix-refactor-js", note: "JS refactor MCP", core: false),
        .init(owner: owner, name: "weavatrix-refactor-plan", url: "https://github.com/Weavatrix/weavatrix-refactor-plan", note: "Refactor plan fingerprints", core: false),
        .init(owner: owner, name: "weavatrix-search-vector", url: "https://github.com/Weavatrix/weavatrix-search-vector", note: "Deterministic vector search", core: false),
        .init(owner: owner, name: "weavatrix-seo-cli", url: "https://github.com/Weavatrix/weavatrix-seo-cli", note: "SEO CLI surface", core: false),
        .init(owner: owner, name: "weavatrix-seo-mcp", url: "https://github.com/Weavatrix/weavatrix-seo-mcp", note: "SEO MCP surface", core: false),
        .init(owner: owner, name: "sweeploom", url: "https://github.com/Weavatrix/sweeploom", note: "Local-first workstation manager", core: false)
    ]

    static var core: [WeavatrixCatalogEntry] { entries.filter(\.core) }

    static func libraryItem(for entry: WeavatrixCatalogEntry) -> LibraryItem {
        LibraryItem(
            id: uuid(for: entry.name),
            name: entry.name,
            owner: entry.owner,
            host: "github.com",
            remoteURL: entry.url,
            defaultBranch: "main",
            origin: .catalog,
            languageHint: entry.name.contains("js") ? "javascript" : "rust",
            addedAt: Date(timeIntervalSince1970: 1_778_000_000),
            nodeCount: 0,
            edgeCount: 0,
            fileCount: 0,
            buildMilliseconds: 0,
            notes: entry.note
        )
    }

    static func uuid(for name: String) -> UUID {
        var bytes = [UInt8](repeating: 0x57, count: 16)
        let data = Array("weavatrix.catalog.\(name)".utf8)
        for (index, byte) in data.enumerated() {
            bytes[index % 16] ^= byte
            bytes[(index &* 5) % 16] = bytes[(index &* 5) % 16] &+ byte
        }
        bytes[6] = (bytes[6] & 0x0F) | 0x50
        bytes[8] = (bytes[8] & 0x3F) | 0x80
        return UUID(uuid: (
            bytes[0], bytes[1], bytes[2], bytes[3],
            bytes[4], bytes[5], bytes[6], bytes[7],
            bytes[8], bytes[9], bytes[10], bytes[11],
            bytes[12], bytes[13], bytes[14], bytes[15]
        ))
    }
}
