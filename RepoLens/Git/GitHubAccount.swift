import Foundation

struct GitHubAccount: Equatable, Sendable {
    var login: String
}

enum GitHubAccountStore {
    private static let loginKey = "github.login"

    static func load() -> GitHubAccount? {
        guard let login = UserDefaults.standard.string(forKey: loginKey)?
            .trimmingCharacters(in: .whitespacesAndNewlines),
              !login.isEmpty
        else { return nil }
        return GitHubAccount(login: login)
    }

    static func save(login: String) {
        UserDefaults.standard.set(login, forKey: loginKey)
    }

    static func clear() {
        UserDefaults.standard.removeObject(forKey: loginKey)
    }
}

struct AccountRepo: Equatable, Sendable {
    var owner: String
    var name: String
    var webURL: String
    var description: String?
    var language: String?
    var defaultBranch: String
    var updatedAt: Date
}

enum GitHubLibrary {
    /// Repositories this app used to insert on its own. They are removed once, not offered again.
    static let seededOwner = "Weavatrix"
    static let seededNames: Set<String> = [
        "weavatrix-rust", "weavatrix", "weavatrix-graph", "weavatrix-parse", "weavatrix-scan",
        "weavatrix-git", "weavatrix-js", "weavatrix-search", "weavatrix-clone", "weavatrix-memory",
        "weavatrix-semantic", "weavatrix-seo", "weavatrix-refactor", "weavatrix-online",
        "weavatrix-loom", "weavatrix-lsp", "weavatrix-edit", "weavatrix-worktree", "weavatrix-md",
        "weavatrix-quality", "weavatrix-site", "weavatrix-benchmarks", "weavatrix-rust-refactor",
        "weavatrix-refactor-js", "weavatrix-refactor-plan", "weavatrix-search-vector",
        "weavatrix-seo-cli", "weavatrix-seo-mcp", "sweeploom"
    ]

    static func isSeeded(_ item: LibraryItem) -> Bool {
        item.owner?.caseInsensitiveCompare(seededOwner) == .orderedSame && seededNames.contains(item.name)
    }

    static func decodeRepos(_ data: Data) throws -> [AccountRepo] {
        let raw = try JSONSerialization.jsonObject(with: data)
        guard let rows = raw as? [[String: Any]] else { return [] }
        return rows.compactMap(accountRepo(from:))
    }

    static func merge(local: [LibraryItem], remotes: [AccountRepo]) -> [LibraryItem] {
        var items = local
        for remote in remotes {
            if let index = items.firstIndex(where: { sameRepository($0, remote) }) {
                items[index].owner = remote.owner
                items[index].host = "github.com"
                items[index].remoteURL = remote.webURL
                items[index].defaultBranch = remote.defaultBranch
                if items[index].languageHint == nil {
                    items[index].languageHint = remote.language
                }
                if items[index].notes == nil {
                    items[index].notes = remote.description
                }
                if items[index].fileCount == 0 && items[index].lastOpenedAt == nil {
                    items[index].addedAt = remote.updatedAt
                }
            } else {
                items.append(
                    LibraryItem(
                        id: UUID(),
                        name: remote.name,
                        owner: remote.owner,
                        host: "github.com",
                        remoteURL: remote.webURL,
                        defaultBranch: remote.defaultBranch,
                        origin: .git,
                        languageHint: remote.language,
                        addedAt: remote.updatedAt,
                        nodeCount: 0,
                        edgeCount: 0,
                        fileCount: 0,
                        buildMilliseconds: 0,
                        notes: remote.description
                    )
                )
            }
        }
        return items
    }

    static func sameRepository(_ item: LibraryItem, _ remote: AccountRepo) -> Bool {
        item.name.caseInsensitiveCompare(remote.name) == .orderedSame
            && item.owner?.caseInsensitiveCompare(remote.owner) == .orderedSame
            && (item.host == nil || item.host == "github.com")
    }

    private static func accountRepo(from row: [String: Any]) -> AccountRepo? {
        guard let name = row["name"] as? String, !name.isEmpty else { return nil }
        let owner = (row["owner"] as? [String: Any])?["login"] as? String ?? ""
        guard !owner.isEmpty else { return nil }
        let web = row["html_url"] as? String ?? "https://github.com/\(owner)/\(name)"
        return AccountRepo(
            owner: owner,
            name: name,
            webURL: web,
            description: row["description"] as? String,
            language: row["language"] as? String,
            defaultBranch: row["default_branch"] as? String ?? "main",
            updatedAt: parseDate(row["updated_at"] as? String)
        )
    }

    private static func parseDate(_ value: String?) -> Date {
        guard let value else { return .distantPast }
        return ISO8601DateFormatter().date(from: value) ?? .distantPast
    }
}
