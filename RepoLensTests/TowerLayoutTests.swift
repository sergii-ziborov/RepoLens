import XCTest
@testable import RepoLens

final class TowerLayoutTests: XCTestCase {
    func testSampleProducesTowersPerFile() {
        let graph = SampleGraph.make()
        let snapshot = TowerLayout.layout(graph: graph, colorMode: .language)
        XCTAssertEqual(snapshot.towers.filter { !$0.isExternal }.count, graph.stats.fileCount)
        XCTAssertFalse(snapshot.plates.isEmpty)
        XCTAssertTrue(snapshot.towers.contains(where: { $0.label == "REST API" }) || graph.endpoints.isEmpty)
        for tower in snapshot.towers {
            XCTAssertFalse(tower.segments.isEmpty)
            XCTAssertGreaterThan(tower.segments.map(\.height).reduce(0, +), 0)
        }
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
