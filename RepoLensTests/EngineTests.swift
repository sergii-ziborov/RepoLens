import XCTest
@testable import RepoLens

final class EngineTests: XCTestCase {
    func testOnDeviceEngineAnalyzesALocalTree() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("repolens-engine-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root.appendingPathComponent("Sources", isDirectory: true), withIntermediateDirectories: true)
        try """
        import Foundation
        struct Token {
            func parse() -> Int { 1 }
        }
        func login() {}
        """.write(to: root.appendingPathComponent("Sources/Auth.swift"), atomically: true, encoding: .utf8)

        let graph = try GraphBuilder.build(name: "demo", root: root)
        XCTAssertEqual(graph.repositoryName, "demo")
        XCTAssertTrue(graph.nodes.contains { $0.kind == .file && $0.id.hasSuffix("Sources/Auth.swift") })
        XCTAssertTrue(graph.nodes.contains { $0.kind == .structType && $0.label.contains("Token") })
        XCTAssertGreaterThan(graph.stats.symbolCount, 0)
        XCTAssertTrue(WeavatrixDevice.version().hasPrefix("weavatrix-rust "))
    }
}
