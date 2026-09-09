import XCTest
@testable import RepoLens

final class URLParsingTests: XCTestCase {
    func testGitHubHTTPS() throws {
        let parsed = try GitURLParser.parse("https://github.com/Weavatrix/weavatrix")
        XCTAssertEqual(parsed.host, "github.com")
        XCTAssertEqual(parsed.owner, "Weavatrix")
        XCTAssertEqual(parsed.name, "weavatrix")
        XCTAssertEqual(parsed.kind, .github)
    }

    func testOwnerRepoShorthand() throws {
        let parsed = try GitURLParser.parse("apple/swift")
        XCTAssertEqual(parsed.host, "github.com")
        XCTAssertEqual(parsed.owner, "apple")
        XCTAssertEqual(parsed.name, "swift")
    }

    func testSSH() throws {
        let parsed = try GitURLParser.parse("git@github.com:sergii-ziborov/repolens.git")
        XCTAssertEqual(parsed.owner, "sergii-ziborov")
        XCTAssertEqual(parsed.name, "repolens")
        XCTAssertEqual(parsed.kind, .github)
    }

    func testTreeBranch() throws {
        let parsed = try GitURLParser.parse("https://github.com/apple/swift/tree/main")
        XCTAssertEqual(parsed.branch, "main")
        XCTAssertEqual(parsed.name, "swift")
    }

    func testGitLab() throws {
        let parsed = try GitURLParser.parse("https://gitlab.com/gitlab-org/gitlab")
        XCTAssertEqual(parsed.kind, .gitlab)
        XCTAssertEqual(parsed.owner, "gitlab-org")
        XCTAssertEqual(parsed.name, "gitlab")
    }

    func testEmpty() {
        XCTAssertThrowsError(try GitURLParser.parse("   "))
    }
}
