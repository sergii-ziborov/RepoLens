import Foundation

enum RepoSearchSort: String, CaseIterable, Identifiable, Sendable {
    case match
    case stars
    case forks
    case updated

    var id: String { rawValue }

    var title: String {
        switch self {
        case .match: "Match"
        case .stars: "Stars"
        case .forks: "Forks"
        case .updated: "Updated"
        }
    }

    /// GitHub `sort`. Best match omits the parameter.
    var apiValue: String? {
        switch self {
        case .match: nil
        case .stars: "stars"
        case .forks: "forks"
        case .updated: "updated"
        }
    }
}

enum RepoSearchScope: String, CaseIterable, Identifiable, Sendable {
    case all
    case library
    case mine

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: "All"
        case .library: "Library"
        case .mine: "Mine"
        }
    }
}

enum RepoStarFloor: Int, CaseIterable, Identifiable, Sendable {
    case any = 0
    case hundred = 100
    case thousand = 1_000
    case tenThousand = 10_000

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .any: "Any ★"
        case .hundred: "100+"
        case .thousand: "1k+"
        case .tenThousand: "10k+"
        }
    }
}

struct RepoSearchRequest: Equatable, Sendable {
    var text: String = ""
    var language: String?
    var starFloor: RepoStarFloor = .any
    var sort: RepoSearchSort = .stars
    var scope: RepoSearchScope = .all

    static let languages = ["Swift", "Rust", "TypeScript", "JavaScript", "Python", "Go", "Kotlin", "C++", "Java", "Ruby"]
    static let pageSize = 30

    var trimmedText: String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func usesGitHub(accountLogin: String?) -> Bool {
        scope != .library && githubQuery(accountLogin: accountLogin) != nil
    }

    /// Qualifiers GitHub understands. Nil when this screen should stay on the local library.
    func githubQuery(accountLogin: String?) -> String? {
        guard scope != .library else { return nil }
        var parts: [String] = []
        let trimmed = trimmedText
        if !trimmed.isEmpty {
            if let parsed = try? GitURLParser.parse(trimmed) {
                if parsed.kind != .zip {
                    parts.append("repo:\(parsed.owner)/\(parsed.name)")
                }
            } else if trimmed.count >= 2 {
                parts.append(trimmed)
            }
        }
        let lowered = parts.joined(separator: " ").lowercased()
        if let language, !language.isEmpty, !lowered.contains("language:") {
            parts.append("language:\"\(language)\"")
        }
        if starFloor.rawValue > 0, !lowered.contains("stars:") {
            parts.append("stars:>=\(starFloor.rawValue)")
        }
        if scope == .mine {
            let login = accountLogin?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if login.isEmpty { return nil }
            if !lowered.contains("user:"), !lowered.contains("org:") {
                parts.append("user:\(login)")
            }
        }
        let query = parts.joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        return query.isEmpty ? nil : query
    }
}

enum RecentRepoSearches {
    private static let key = "github.search.recent"

    static func load() -> [String] {
        UserDefaults.standard.stringArray(forKey: key) ?? []
    }

    static func remember(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else { return }
        var items = load().filter { $0.caseInsensitiveCompare(trimmed) != .orderedSame }
        items.insert(trimmed, at: 0)
        UserDefaults.standard.set(Array(items.prefix(8)), forKey: key)
    }

    static func clear() {
        UserDefaults.standard.removeObject(forKey: key)
    }
}
