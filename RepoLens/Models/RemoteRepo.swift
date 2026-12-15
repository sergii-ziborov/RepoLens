import Foundation

struct RemoteRepo: Identifiable, Hashable, Sendable {
    var id: String { "\(host)/\(owner)/\(name)" }
    var host: String
    var owner: String
    var name: String
    var description: String?
    var language: String?
    var stars: Int?
    var forks: Int?
    var defaultBranch: String
    var cloneURL: String
    var webURL: String
    var isPrivate: Bool
    var updatedAt: Date? = nil
    var topics: [String] = []
    var license: String? = nil
    var avatarURL: String? = nil
}

enum GitURLParseError: LocalizedError, Equatable {
    case empty
    case unsupported(String)

    var errorDescription: String? {
        switch self {
        case .empty:
            "Paste a GitHub, GitLab, Bitbucket, Codeberg, or .git URL."
        case .unsupported(let value):
            "Could not read a repository from “\(value)”."
        }
    }
}

struct ParsedGitURL: Equatable, Sendable {
    var host: String
    var owner: String
    var name: String
    var branch: String?
    var kind: HostKind
    var archiveURL: URL? = nil

    enum HostKind: String, Sendable {
        case github
        case gitlab
        case bitbucket
        case codeberg
        case generic
        case zip
    }

    var displayName: String { name }
    var webURL: String { "https://\(host)/\(owner)/\(name)" }
}

enum GitURLParser {
    static func parse(_ raw: String) throws -> ParsedGitURL {
        var value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { throw GitURLParseError.empty }

        if value.hasPrefix("ssh://git@") {
            value = "https://" + value.dropFirst("ssh://git@".count)
        } else if value.hasPrefix("git@") {
            let rest = String(value.dropFirst(4))
            if let colon = rest.firstIndex(of: ":") {
                value = "https://" + rest[..<colon] + "/" + rest[rest.index(after: colon)...]
            } else {
                value = "https://" + rest
            }
        }

        if value.hasSuffix(".zip") || value.contains("/zipball/") || value.contains("/archive/") {
            if let url = URL(string: value), url.scheme == "https", let host = url.host, url.user == nil, url.password == nil {
                let parts = url.path.split(separator: "/").map(String.init).filter { !$0.isEmpty }
                let owner = parts.first ?? "import"
                let last = parts.last?.replacingOccurrences(of: ".zip", with: "") ?? "repo"
                return ParsedGitURL(host: host, owner: owner, name: last, branch: nil, kind: .zip, archiveURL: url)
            }
        }

        if !value.contains("://") {
            let slashCount = value.split(separator: "/").count
            if slashCount == 2, !value.contains(".") {
                value = "https://github.com/" + value
            } else {
                value = "https://" + value
            }
        }

        if value.hasSuffix(".git") {
            value.removeLast(4)
        }

        guard let url = URL(string: value), url.scheme == "https", let host = url.host,
              url.user == nil, url.password == nil, url.port == nil else {
            throw GitURLParseError.unsupported(raw)
        }

        var parts = url.path.split(separator: "/").map(String.init).filter { !$0.isEmpty }
        var branch: String?
        if let treeIndex = parts.firstIndex(of: "tree"), parts.indices.contains(treeIndex + 1) {
            branch = parts[treeIndex + 1]
            parts = Array(parts.prefix(treeIndex))
        }
        if let blobIndex = parts.firstIndex(of: "blob") {
            parts = Array(parts.prefix(blobIndex))
        }

        guard parts.count >= 2 else {
            throw GitURLParseError.unsupported(raw)
        }

        let owner = parts[0]
        let name = parts[1]
        let kind: ParsedGitURL.HostKind
        switch host.replacingOccurrences(of: "www.", with: "") {
        case "github.com": kind = .github
        case "gitlab.com": kind = .gitlab
        case "bitbucket.org": kind = .bitbucket
        case "codeberg.org": kind = .codeberg
        default:
            kind = host.contains("gitlab") ? .gitlab : .generic
        }

        return ParsedGitURL(host: host.replacingOccurrences(of: "www.", with: ""), owner: owner, name: name, branch: branch, kind: kind)
    }
}

extension RemoteRepo {
    /// Compact star count, independent of the device locale: 999, 1.2k, 108k, 1.5M.
    static func formatCount(_ value: Int) -> String {
        let value = max(value, 0)
        if value < 1_000 { return "\(value)" }
        if value >= 999_500 {
            return compact(Double(value) / 1_000_000, suffix: "M")
        }
        return compact(Double(value) / 1_000, suffix: "k")
    }

    var starText: String? {
        stars.map(Self.formatCount)
    }

    private static func compact(_ scaled: Double, suffix: String) -> String {
        if scaled >= 10 {
            return "\(Int(scaled.rounded(.toNearestOrAwayFromZero)))\(suffix)"
        }
        let tenths = Int((scaled * 10).rounded(.toNearestOrAwayFromZero))
        let whole = tenths / 10
        let fraction = tenths % 10
        if whole >= 10 || fraction == 0 { return "\(whole)\(suffix)" }
        return "\(whole).\(fraction)\(suffix)"
    }
}
