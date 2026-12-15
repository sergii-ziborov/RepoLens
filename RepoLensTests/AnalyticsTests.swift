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

    func testLargeLayoutStaysWithinInteractiveBudget() {
        let graph = makeLargeGraph(fileCount: 720)
        let started = CFAbsoluteTimeGetCurrent()
        let snapshot = ForceLayout.layout(
            graph: graph,
            layer: .overview,
            colorMode: .community,
            selectedID: nil
        )
        let elapsed = CFAbsoluteTimeGetCurrent() - started

        XCTAssertEqual(snapshot.nodes.count, 720)
        XCTAssertLessThan(elapsed, 1.0, "Large layout took \(elapsed)s")
        XCTAssertTrue(snapshot.nodes.allSatisfy {
            $0.position.x.isFinite && $0.position.y.isFinite && $0.position.z.isFinite
        })
    }

    private func makeLargeGraph(fileCount: Int) -> RepoGraph {
        let nodes = (0..<fileCount).map { index in
            GraphNode(
                id: String(format: "src/file-%04d.swift", index),
                label: "file-\(index).swift",
                kind: .file,
                language: "swift",
                sourceFile: String(format: "src/file-%04d.swift", index),
                community: index % 12,
                inDegree: index == 0 ? 0 : 1,
                outDegree: index == fileCount - 1 ? 0 : 1,
                lineCount: 24 + index % 120
            )
        }
        let edges = (0..<max(0, fileCount - 1)).map { index in
            GraphEdge(source: nodes[index].id, target: nodes[index + 1].id, relation: .imports)
        }
        return RepoGraph(
            repositoryName: "large-layout-fixture",
            revision: "test",
            nodes: nodes,
            edges: edges,
            stats: GraphStats(
                nodeCount: nodes.count,
                edgeCount: edges.count,
                fileCount: nodes.count,
                symbolCount: 0,
                languages: ["swift": nodes.count],
                kinds: [NodeKind.file.rawValue: nodes.count],
                relations: [RelationKind.imports.rawValue: edges.count],
                buildMilliseconds: 0,
                truncatedFiles: false
            ),
            godNodes: [],
            communities: [],
            modules: [],
            endpoints: [],
            truncatedToTopFiles: nil,
            health: nil,
            architecture: nil
        )
    }
}
