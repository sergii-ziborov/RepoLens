import Foundation

enum GitHostError: LocalizedError {
    case badResponse(Int)
    case emptyArchive
    case rateLimited
    case unauthorized
    case notFound

    var errorDescription: String? {
        switch self {
        case .badResponse(let code): "The Git host returned HTTP \(code)."
        case .emptyArchive: "The downloaded archive was empty."
        case .rateLimited: "GitHub rate-limited this device. Sign in, or wait and try again."
        case .unauthorized: "GitHub rejected the token. Create a new one and sign in again."
        case .notFound: "That GitHub account or repository was not found, or it is private."
        }
    }
}

struct RepoSearchPage: Sendable {
    var repos: [RemoteRepo]
    var totalCount: Int
    var page: Int
    var hasMore: Bool
}

struct GitHubSearchResult: Decodable {
    struct Item: Decodable {
        var full_name: String
        var description: String?
        var html_url: String
        var clone_url: String?
        var stargazers_count: Int
        var forks_count: Int?
        var language: String?
        var default_branch: String?
        var `private`: Bool?
        var updated_at: String?
        var topics: [String]?
        var license: License?
        var owner: Owner
        struct Owner: Decodable {
            var login: String
            var avatar_url: String?
        }
        struct License: Decodable {
            var spdx_id: String?
        }
    }
    var total_count: Int
    var items: [Item]
}

enum GitHostClient {
    static func metadata(for parsed: ParsedGitURL, token: String?) async throws -> RemoteRepo {
        switch parsed.kind {
        case .github:
            let url = URL(string: "https://api.github.com/repos/\(parsed.owner)/\(parsed.name)")!
            let json = try await getJSON(url, token: token)
            let branch = json["default_branch"] as? String ?? parsed.branch ?? "main"
            return RemoteRepo(
                host: "github.com",
                owner: parsed.owner,
                name: parsed.name,
                description: json["description"] as? String,
                language: json["language"] as? String,
                stars: json["stargazers_count"] as? Int,
                forks: json["forks_count"] as? Int,
                defaultBranch: branch,
                cloneURL: json["clone_url"] as? String ?? "https://github.com/\(parsed.owner)/\(parsed.name).git",
                webURL: json["html_url"] as? String ?? parsed.webURL,
                isPrivate: json["private"] as? Bool ?? false
            )
        case .gitlab:
            let path = "\(parsed.owner)/\(parsed.name)"
            let allowed = CharacterSet.urlPathAllowed.subtracting(CharacterSet(charactersIn: "/%"))
            guard let encoded = path.addingPercentEncoding(withAllowedCharacters: allowed),
                  let url = URL(string: "https://\(parsed.host)/api/v4/projects/\(encoded)") else {
                throw GitURLParseError.unsupported(parsed.webURL)
            }
            let json = try await getJSON(url, token: token, gitlab: true)
            return RemoteRepo(
                host: parsed.host,
                owner: parsed.owner,
                name: parsed.name,
                description: json["description"] as? String,
                language: nil,
                stars: json["star_count"] as? Int,
                forks: json["forks_count"] as? Int,
                defaultBranch: json["default_branch"] as? String ?? parsed.branch ?? "main",
                cloneURL: json["http_url_to_repo"] as? String ?? parsed.webURL + ".git",
                webURL: json["web_url"] as? String ?? parsed.webURL,
                isPrivate: (json["visibility"] as? String) == "private"
            )
        default:
            return RemoteRepo(
                host: parsed.host,
                owner: parsed.owner,
                name: parsed.name,
                description: nil,
                language: nil,
                stars: nil,
                forks: nil,
                defaultBranch: parsed.branch ?? "main",
                cloneURL: parsed.webURL + ".git",
                webURL: parsed.webURL,
                isPrivate: false
            )
        }
    }

    static func currentUser(token: String) async throws -> String {
        let url = URL(string: "https://api.github.com/user")!
        let json = try await getJSON(url, token: token)
        guard let login = json["login"] as? String, !login.isEmpty else {
            throw GitHostError.unauthorized
        }
        return login
    }

    static func accountRepositories(login: String, token: String?) async throws -> [AccountRepo] {
        var collected: [AccountRepo] = []
        for page in 1...3 {
            var components = URLComponents(string: "https://api.github.com/user/repos")!
            if token?.isEmpty != false {
                let encoded = login.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? login
                components = URLComponents(string: "https://api.github.com/users/\(encoded)/repos")!
            }
            var items = [
                URLQueryItem(name: "sort", value: "updated"),
                URLQueryItem(name: "per_page", value: "100"),
                URLQueryItem(name: "page", value: String(page))
            ]
            if token?.isEmpty == false {
                items.append(URLQueryItem(name: "affiliation", value: "owner,collaborator,organization_member"))
            } else {
                items.append(URLQueryItem(name: "type", value: "owner"))
            }
            components.queryItems = items
            guard let url = components.url else { break }
            var request = URLRequest(url: url)
            applyGitHubHeaders(&request, token: token)
            let (data, response) = try await URLSession.shared.data(for: request)
            try throwIfNeeded(response)
            let batch = try GitHubLibrary.decodeRepos(data)
            collected.append(contentsOf: batch)
            if batch.count < 100 { break }
        }
        return collected
    }

    static func searchRepositories(
        _ request: RepoSearchRequest,
        accountLogin: String?,
        page: Int,
        token: String?
    ) async throws -> RepoSearchPage {
        guard let query = request.githubQuery(accountLogin: accountLogin) else {
            return RepoSearchPage(repos: [], totalCount: 0, page: page, hasMore: false)
        }
        let page = max(page, 1)
        var components = URLComponents(string: "https://api.github.com/search/repositories")!
        var items = [
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "per_page", value: String(RepoSearchRequest.pageSize)),
            URLQueryItem(name: "page", value: String(page)),
            URLQueryItem(name: "order", value: "desc")
        ]
        if let sort = request.sort.apiValue {
            items.append(URLQueryItem(name: "sort", value: sort))
        }
        components.queryItems = items
        guard let url = components.url else {
            return RepoSearchPage(repos: [], totalCount: 0, page: page, hasMore: false)
        }
        var http = URLRequest(url: url)
        applyGitHubHeaders(&http, token: token)
        let (data, response) = try await URLSession.shared.data(for: http)
        try throwIfNeeded(response)
        let decoded = try JSONDecoder().decode(GitHubSearchResult.self, from: data)
        let repos = decoded.items.map(remoteRepo(from:))
        let fetched = page * RepoSearchRequest.pageSize
        let hasMore = repos.count == RepoSearchRequest.pageSize && fetched < min(decoded.total_count, 1_000)
        return RepoSearchPage(repos: repos, totalCount: decoded.total_count, page: page, hasMore: hasMore)
    }

    private static func remoteRepo(from item: GitHubSearchResult.Item) -> RemoteRepo {
        let parts = item.full_name.split(separator: "/")
        let name = parts.count > 1 ? String(parts[1]) : item.full_name
        let license = item.license?.spdx_id.flatMap { $0 == "NOASSERTION" ? nil : $0 }
        return RemoteRepo(
            host: "github.com",
            owner: item.owner.login,
            name: name,
            description: item.description,
            language: item.language,
            stars: item.stargazers_count,
            forks: item.forks_count,
            defaultBranch: item.default_branch ?? "main",
            cloneURL: item.clone_url ?? "https://github.com/\(item.owner.login)/\(name).git",
            webURL: item.html_url,
            isPrivate: item.private ?? false,
            updatedAt: item.updated_at.flatMap { ISO8601DateFormatter().date(from: $0) },
            topics: item.topics ?? [],
            license: license,
            avatarURL: item.owner.avatar_url
        )
    }

    static func downloadArchive(url: URL) async throws -> Data {
        var request = URLRequest(url: url)
        request.timeoutInterval = 120
        let (data, response) = try await URLSession.shared.data(for: request)
        try throwIfNeeded(response)
        if data.isEmpty { throw GitHostError.emptyArchive }
        return data
    }

    private static func getJSON(_ url: URL, token: String?, gitlab: Bool = false) async throws -> [String: Any] {
        var request = URLRequest(url: url)
        if gitlab {
            request.setValue("Weavatrix-Mobile/1.0", forHTTPHeaderField: "User-Agent")
            if let token, !token.isEmpty {
                request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            }
        } else {
            applyGitHubHeaders(&request, token: token)
        }
        let (data, response) = try await URLSession.shared.data(for: request)
        try throwIfNeeded(response)
        let object = try JSONSerialization.jsonObject(with: data)
        return object as? [String: Any] ?? [:]
    }

    private static func applyGitHubHeaders(_ request: inout URLRequest, token: String?) {
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Weavatrix-Mobile/1.0", forHTTPHeaderField: "User-Agent")
        if let token, !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
    }

    private static func throwIfNeeded(_ response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse else { return }
        switch http.statusCode {
        case 200...299: return
        case 401, 403:
            if http.value(forHTTPHeaderField: "X-RateLimit-Remaining") == "0" {
                throw GitHostError.rateLimited
            }
            throw http.statusCode == 401 ? GitHostError.unauthorized : GitHostError.rateLimited
        case 404: throw GitHostError.notFound
        default: throw GitHostError.badResponse(http.statusCode)
        }
    }
}
