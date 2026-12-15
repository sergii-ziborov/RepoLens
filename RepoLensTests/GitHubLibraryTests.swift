import XCTest
@testable import RepoLens

final class GitHubLibraryTests: XCTestCase {
    func testStarCountsStayCompact() {
        XCTAssertEqual(RemoteRepo.formatCount(999), "999")
        XCTAssertEqual(RemoteRepo.formatCount(1_000), "1k")
        XCTAssertEqual(RemoteRepo.formatCount(1_250), "1.3k")
        XCTAssertEqual(RemoteRepo.formatCount(108_400), "108k")
        XCTAssertEqual(RemoteRepo.formatCount(1_500_000), "1.5M")
        XCTAssertEqual(RemoteRepo.formatCount(2_000_000), "2M")
    }

    func testSearchQueryBuildsQualifiers() {
        var request = RepoSearchRequest()
        XCTAssertNil(request.githubQuery(accountLogin: nil))

        request.text = "serde"
        XCTAssertEqual(request.githubQuery(accountLogin: nil), "serde")

        request.language = "Rust"
        request.starFloor = .thousand
        XCTAssertEqual(request.githubQuery(accountLogin: nil), "serde language:\"Rust\" stars:>=1000")

        request.text = "language:go stars:>5 tokio"
        XCTAssertEqual(request.githubQuery(accountLogin: nil), "language:go stars:>5 tokio")

        request = RepoSearchRequest(language: "C++")
        XCTAssertEqual(request.githubQuery(accountLogin: nil), "language:\"C++\"")

        request = RepoSearchRequest(scope: .mine)
        XCTAssertNil(request.githubQuery(accountLogin: nil))
        XCTAssertEqual(request.githubQuery(accountLogin: "sergii-ziborov"), "user:sergii-ziborov")

        request = RepoSearchRequest(text: "https://github.com/rust-lang/rust")
        XCTAssertEqual(request.githubQuery(accountLogin: nil), "repo:rust-lang/rust")

        request.scope = .library
        XCTAssertNil(request.githubQuery(accountLogin: "sergii-ziborov"))
    }

    func testDecodeOrdersByThePayloadAndKeepsOwner() throws {
        let json = """
        [
          {
            "name": "cardavela",
            "full_name": "sergii-ziborov/cardavela",
            "private": true,
            "html_url": "https://github.com/sergii-ziborov/cardavela",
            "description": "Cards",
            "language": "Swift",
            "default_branch": "main",
            "updated_at": "2026-11-18T10:23:50Z",
            "owner": { "login": "sergii-ziborov" }
          }
        ]
        """.data(using: .utf8)!
        let repos = try GitHubLibrary.decodeRepos(json)
        XCTAssertEqual(repos.count, 1)
        XCTAssertEqual(repos[0].owner, "sergii-ziborov")
        XCTAssertEqual(repos[0].name, "cardavela")
        XCTAssertEqual(repos[0].language, "Swift")
        XCTAssertGreaterThan(repos[0].updatedAt, .distantPast)
    }

    func testMergeKeepsADownloadedGraphAndAddsTheAccount() {
        let kept = LibraryItem(
            id: UUID(),
            name: "cardavela",
            owner: "sergii-ziborov",
            host: "github.com",
            remoteURL: "https://github.com/sergii-ziborov/cardavela",
            origin: .git,
            addedAt: Date(timeIntervalSince1970: 10),
            nodeCount: 4,
            edgeCount: 5,
            fileCount: 2,
            buildMilliseconds: 8
        )
        let other = LibraryItem(
            id: UUID(),
            name: "notes",
            owner: "apple",
            host: "github.com",
            remoteURL: "https://github.com/apple/notes",
            origin: .git,
            addedAt: Date(timeIntervalSince1970: 20),
            nodeCount: 1,
            edgeCount: 1,
            fileCount: 1,
            buildMilliseconds: 1
        )
        let remote = AccountRepo(
            owner: "sergii-ziborov",
            name: "lad",
            webURL: "https://github.com/sergii-ziborov/lad",
            description: nil,
            language: "Swift",
            defaultBranch: "main",
            updatedAt: Date(timeIntervalSince1970: 50)
        )
        let merged = GitHubLibrary.merge(local: [kept, other], remotes: [remote])
        XCTAssertEqual(merged.count, 3)
        XCTAssertEqual(merged.first { $0.name == "cardavela" }?.fileCount, 2)
        XCTAssertNotNil(merged.first { $0.name == "notes" })
        XCTAssertEqual(merged.first { $0.name == "lad" }?.owner, "sergii-ziborov")
        XCTAssertEqual(merged.first { $0.name == "lad" }?.fileCount, 0)
    }

    func testSeededFamilyIsRecognized() {
        let item = LibraryItem(
            id: UUID(),
            name: "weavatrix-js",
            owner: "Weavatrix",
            host: "github.com",
            origin: .git,
            addedAt: Date(),
            nodeCount: 1,
            edgeCount: 1,
            fileCount: 1,
            buildMilliseconds: 1
        )
        XCTAssertTrue(GitHubLibrary.isSeeded(item))
        var own = item
        own.owner = "sergii-ziborov"
        XCTAssertFalse(GitHubLibrary.isSeeded(own))
    }
}
