import XCTest
@testable import RepoLens

final class GraphJSONTests: XCTestCase {
    func testRoundTripSample() throws {
        let graph = SampleGraph.make()
        let data = try GraphJSONCodec.encode(graph)
        let decoded = try GraphJSONCodec.decode(data)
        XCTAssertEqual(decoded.nodes.count, graph.nodes.count)
        XCTAssertEqual(decoded.edges.count, graph.edges.count)
        XCTAssertEqual(decoded.repositoryName, graph.repositoryName)
    }

    func testWeavatrixLinksShape() throws {
        let json = """
        {
          "nodes": [
            {"id": "src/a.ts", "label": "a.ts", "file_type": "code", "community": 0},
            {"id": "src/b.ts", "label": "b.ts", "file_type": "code", "community": 0}
          ],
          "links": [
            {"source": "src/a.ts", "target": "src/b.ts", "relation": "imports", "confidence": "EXTRACTED"}
          ]
        }
        """.data(using: .utf8)!
        let graph = try GraphJSONCodec.decode(json)
        XCTAssertEqual(graph.nodes.count, 2)
        XCTAssertEqual(graph.edges.first?.relation, .imports)
        XCTAssertEqual(graph.files().count, 2)
    }
}
