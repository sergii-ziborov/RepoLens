import XCTest
@testable import RepoLens

final class GraphBuilderTests: XCTestCase {
    func testExtractsSwiftImportsAndSymbols() {
        let file = ScannedFile(
            relativePath: "Sources/App/Auth.swift",
            language: .swift,
            source: """
            import Foundation
            struct Token {
                func parse() {}
            }
            func login() {
                parse()
            }
            """
        )
        let graph = GraphBuilder.build(name: "demo", files: [file])
        XCTAssertTrue(graph.nodes.contains(where: { $0.kind == .file && $0.id == "Sources/App/Auth.swift" }))
        XCTAssertTrue(graph.nodes.contains(where: { $0.kind == .structType && $0.label.contains("Token") }))
        XCTAssertTrue(graph.nodes.contains(where: { $0.kind == .function && $0.id.contains("login") }))
        XCTAssertTrue(graph.edges.contains(where: { $0.relation == .imports && $0.target == "ext:Foundation" }))
        XCTAssertTrue(graph.nodes.contains(where: { $0.kind == .package && $0.id == "pkg:Sources" }))
    }

    func testResolvesRelativeTypeScriptImport() {
        let files = [
            ScannedFile(relativePath: "web/app.ts", language: .typescript, source: "import { api } from \"./client\";\nexport function boot() { api(); }\n"),
            ScannedFile(relativePath: "web/client.ts", language: .typescript, source: "export function api() {}\n")
        ]
        let graph = GraphBuilder.build(name: "web", files: files)
        XCTAssertTrue(graph.edges.contains(where: { $0.relation == .imports && $0.source == "web/app.ts" && $0.target == "web/client.ts" }))
    }

    func testSampleGraphIsUseful() {
        let graph = SampleGraph.make()
        XCTAssertGreaterThan(graph.stats.fileCount, 5)
        XCTAssertGreaterThan(graph.stats.nodeCount, 10)
        XCTAssertFalse(graph.godNodes.isEmpty)
        XCTAssertFalse(graph.communities.isEmpty)
        XCTAssertFalse(graph.modules.isEmpty)
    }
}
