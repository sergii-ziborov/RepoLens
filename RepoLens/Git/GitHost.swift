import Foundation

enum GitHostError: LocalizedError {
    case badResponse(Int)
    case missingArchive
    case emptyArchive
    case rateLimited
    case unauthorized
    case notFound

    var errorDescription: String? {
        switch self {
        case .badResponse(let code): "The Git host returned HTTP \(code)."
        case .missingArchive: "The archive URL could not be built."
        case .emptyArchive: "The downloaded archive was empty."
        case .rateLimited: "GitHub rate-limited this device. Add a token in Settings, or wait."
        case .unauthorized: "The token was rejected. Check it in Settings."
        case .notFound: "That repository was not found, or it is private without a token."
        }
    }
}

struct GitHubSearchResult: Decodable {
    struct Item: Decodable {
        var full_name: String
        var description: String?
        var html_url: String
        var clone_url: String
        var stargazers_count: Int
        var language: String?
        var default_branch: String
        var `private`: Bool
        var owner: Owner
        struct Owner: Decodable {
            var login: String
        }
    }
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
                defaultBranch: branch,
                cloneURL: json["clone_url"] as? String ?? "https://github.com/\(parsed.owner)/\(parsed.name).git",
                webURL: json["html_url"] as? String ?? parsed.webURL,
                isPrivate: json["private"] as? Bool ?? false
            )
        case .gitlab:
            let encoded = "\(parsed.owner)/\(parsed.name)".addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? "\(parsed.owner)%2F\(parsed.name)"
            let url = URL(string: "https://\(parsed.host)/api/v4/projects/\(encoded)")!
            let json = try await getJSON(url, token: token, gitlab: true)
            return RemoteRepo(
                host: parsed.host,
                owner: parsed.owner,
                name: parsed.name,
                description: json["description"] as? String,
                language: nil,
                stars: json["star_count"] as? Int,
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
                defaultBranch: parsed.branch ?? "main",
                cloneURL: parsed.webURL + ".git",
                webURL: parsed.webURL,
                isPrivate: false
            )
        }
    }

    static func searchGitHub(_ query: String, token: String?) async throws -> [RemoteRepo] {
        var components = URLComponents(string: "https://api.github.com/search/repositories")!
        components.queryItems = [
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "sort", value: "stars"),
            URLQueryItem(name: "per_page", value: "20")
        ]
        guard let url = components.url else { return [] }
        var request = URLRequest(url: url)
        applyGitHubHeaders(&request, token: token)
        let (data, response) = try await URLSession.shared.data(for: request)
        try throwIfNeeded(response)
        let decoded = try JSONDecoder().decode(GitHubSearchResult.self, from: data)
        return decoded.items.map { item in
            let parts = item.full_name.split(separator: "/")
            return RemoteRepo(
                host: "github.com",
                owner: item.owner.login,
                name: parts.count > 1 ? String(parts[1]) : item.full_name,
                description: item.description,
                language: item.language,
                stars: item.stargazers_count,
                defaultBranch: item.default_branch,
                cloneURL: item.clone_url,
                webURL: item.html_url,
                isPrivate: item.private
            )
        }
    }

    static func archiveURL(for parsed: ParsedGitURL, branch: String) -> URL? {
        switch parsed.kind {
        case .github:
            return URL(string: "https://codeload.github.com/\(parsed.owner)/\(parsed.name)/zip/refs/heads/\(branch)")
        case .gitlab:
            let encoded = "\(parsed.owner)/\(parsed.name)".addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? "\(parsed.owner)%2F\(parsed.name)"
            return URL(string: "https://\(parsed.host)/api/v4/projects/\(encoded)/repository/archive.zip?sha=\(branch)")
        case .bitbucket:
            return URL(string: "https://bitbucket.org/\(parsed.owner)/\(parsed.name)/get/\(branch).zip")
        case .codeberg:
            return URL(string: "https://codeberg.org/\(parsed.owner)/\(parsed.name)/archive/\(branch).zip")
        case .generic:
            return URL(string: "https://\(parsed.host)/\(parsed.owner)/\(parsed.name)/archive/refs/heads/\(branch).zip")
        case .zip:
            return URL(string: "https://\(parsed.host)/\(parsed.owner)/\(parsed.name)")
        }
    }

    static func downloadArchive(url: URL, token: String?, gitlab: Bool = false) async throws -> Data {
        var request = URLRequest(url: url)
        request.timeoutInterval = 120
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
