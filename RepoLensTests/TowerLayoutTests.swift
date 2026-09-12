import XCTest
@testable import RepoLens

final class TowerLayoutTests: XCTestCase {
    func testSampleProducesTowersPerFile() {
        let graph = SampleGraph.make()
        let snapshot = TowerLayout.layout(graph: graph, colorMode: .language)
        XCTAssertEqual(snapshot.towers.filter { !$0.isExternal }.count, graph.stats.fileCount)
        XCTAssertFalse(snapshot.plates.isEmpty)
        XCTAssertFalse(snapshot.roads.isEmpty)
        XCTAssertTrue(snapshot.towers.contains(where: { $0.label == "REST API" }) || graph.endpoints.isEmpty)
        for tower in snapshot.towers {
            XCTAssertFalse(tower.segments.isEmpty)
            XCTAssertGreaterThan(tower.segments.map(\.height).reduce(0, +), 0)
        }
    }

    func testLayoutMatchesCyberboardSpacingAndCentersModules() {
        let snapshot = TowerLayout.layout(graph: SampleGraph.make(), colorMode: .language)
        let plateCenterX = snapshot.plates.map(\.cx).reduce(0, +) / Float(snapshot.plates.count)
        let plateCenterZ = snapshot.plates.map(\.cz).reduce(0, +) / Float(snapshot.plates.count)
        XCTAssertEqual(plateCenterX, 0, accuracy: TowerLayout.fileSpacing)
        XCTAssertEqual(plateCenterZ, 0, accuracy: TowerLayout.fileSpacing)

        let members = Dictionary(grouping: snapshot.towers.filter { !$0.isExternal }, by: \.module)
        for towers in members.values where towers.count > 1 {
            let distances = towers.enumerated().flatMap { index, tower in
                towers.dropFirst(index + 1).map { other in
                    max(abs(tower.x - other.x), abs(tower.z - other.z))
                }
            }
            XCTAssertTrue(distances.contains(where: { abs($0 - TowerLayout.fileSpacing) < 0.01 }))
        }
    }

    func testBuilderUsesRealSymbolSpansForTowerHeights() {
        let source = """
        func first() {
          let a = 1
          let b = 2
          let c = 3
        }

        func second() {}
        """
        let graph = GraphBuilder.build(
            name: "spans",
            files: [ScannedFile(relativePath: "main.swift", language: .swift, source: source)]
        )
        let first = graph.nodes.first { $0.label == "first()" }
        let second = graph.nodes.first { $0.label == "second()" }
        XCTAssertEqual(first?.lineCount, 6)
        XCTAssertEqual(second?.lineCount, 1)
        XCTAssertNotEqual(first?.lineCount, second?.lineCount)
    }

    func testCatalogUUIDsAreStable() {
        let a = WeavatrixCatalog.uuid(for: "weavatrix-rust")
        let b = WeavatrixCatalog.uuid(for: "weavatrix-rust")
        XCTAssertEqual(a, b)
        XCTAssertNotEqual(a, WeavatrixCatalog.uuid(for: "weavatrix-graph"))
    }

    func testCrossRepoSharedDependency() {
        let left = SampleGraph.make()
        var right = SampleGraph.make()
        right.repositoryName = "other"
        let hits = CrossRepo.intersections(graphs: [("orbits-sample", left), ("other", right)])
        XCTAssertFalse(hits.isEmpty)
    }
}
