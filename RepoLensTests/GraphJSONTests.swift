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
        XCTAssertNil(graph.health)
        XCTAssertNil(graph.architecture)
    }

    func testHealthAndArchitectureRoundTrip() throws {
        let json = """
        {
          "name": "sample",
          "nodes": [
            {"id": "src/a.rs", "label": "a.rs", "kind": "file"}
          ],
          "links": [],
          "health": {
            "status": "REVIEW",
            "dependencies": {
              "status": "REVIEW",
              "declared": 2,
              "findings_total": 1,
              "findings": [{
                "severity": "medium",
                "rule": "dependency.missing_declaration",
                "message": "external import has no matching supported manifest declaration",
                "file": "",
                "package": "serde"
              }]
            },
            "runtime": {"status": "PASS", "files_scanned": 4, "findings_total": 0, "findings": []},
            "tests": {"status": "NOT_MEASURED", "reason": "no revision-bound external test evidence was provided"},
            "cycles": 0,
            "diagnostics": 0
          },
          "architecture": {
            "contract_state": "NOT_CONFIGURED",
            "enforceable": false,
            "violations": 0,
            "violation_samples": [],
            "status": "COMPLETE",
            "components_total": 1,
            "components": [{"path": "src", "files": 1}],
            "packages_total": 1,
            "packages": [{"name": "sample", "path": "", "ecosystem": "cargo"}],
            "edges_total": 0,
            "coupling": [],
            "cycles_total": 0,
            "hypotheses": [{"name": "modular_source", "status": "INSUFFICIENT_EVIDENCE", "dimension": "source_organization"}]
          }
        }
        """.data(using: .utf8)!
        let graph = try GraphJSONCodec.decode(json)
        XCTAssertEqual(graph.health?.status, "REVIEW")
        XCTAssertEqual(graph.health?.dependencies.findings.first?.package, "serde")
        XCTAssertEqual(graph.health?.testsStatus, "NOT_MEASURED")
        XCTAssertEqual(graph.architecture?.contractState, "NOT_CONFIGURED")
        XCTAssertEqual(graph.architecture?.components.first?.path, "src")
        XCTAssertEqual(graph.architecture?.hypotheses.first?.name, "modular_source")

        let encoded = try GraphJSONCodec.encode(graph)
        let again = try GraphJSONCodec.decode(encoded)
        XCTAssertEqual(again.health, graph.health)
        XCTAssertEqual(again.architecture, graph.architecture)
    }
}
