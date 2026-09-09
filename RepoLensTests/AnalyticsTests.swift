import XCTest
@testable import RepoLens

final class AnalyticsTests: XCTestCase {
    func testShortestPath() {
        let graph = SampleGraph.make()
        let files = graph.files().map(\.id)
        guard let start = files.first, let end = files.last else {
            return XCTFail("sample missing files")
        }
        XCTAssertEqual(GraphAnalytics.shortestPath(in: graph, from: start, to: start), [start])
        if start != end {
            let elsewhere = GraphAnalytics.shortestPath(in: graph, from: start, to: end, maxHops: 20)
            XCTAssertEqual(elsewhere.first, start)
            XCTAssertEqual(elsewhere.last, end)
        }
    }

    func testGodNodesPreferHighDegree() {
        let graph = SampleGraph.make()
        let degrees = graph.godNodes.map(\.degree)
        XCTAssertEqual(degrees, degrees.sorted(by: >))
        XCTAssertGreaterThan(degrees.first ?? 0, 0)
    }

    func testLayoutProducesFinitePositions() {
        let graph = SampleGraph.make()
        let snapshot = ForceLayout.layout(graph: graph, layer: .overview, colorMode: .language, selectedID: nil, iterations: 20)
        XCTAssertFalse(snapshot.nodes.isEmpty)
        for node in snapshot.nodes {
            XCTAssert(node.position.x.isFinite)
            XCTAssert(node.position.y.isFinite)
            XCTAssert(node.position.z.isFinite)
        }
    }
}
