import Foundation

enum GraphJSONCodec {
    static func decode(_ data: Data) throws -> RepoGraph {
        let object = try JSONSerialization.jsonObject(with: data)
        guard let root = object as? [String: Any] else {
            throw GraphJSONError.notAnObject
        }
        return try decode(root)
    }

    static func decode(_ root: [String: Any]) throws -> RepoGraph {
        let rawNodes = (root["nodes"] as? [[String: Any]]) ?? []
        let rawEdges = (root["edges"] as? [[String: Any]])
            ?? (root["links"] as? [[String: Any]])
            ?? []
        guard !rawNodes.isEmpty else { throw GraphJSONError.empty }

        var nodes: [GraphNode] = rawNodes.compactMap { raw in
            guard let id = string(raw["id"]) else { return nil }
            let label = string(raw["label"]) ?? URL(fileURLWithPath: id).lastPathComponent
            let kind = NodeKind.infer(
                from: string(raw["kind"])
                    ?? string(raw["symbol_kind"])
                    ?? string(raw["file_type"])
            )
            let inferredKind: NodeKind = {
                if kind != .unknown { return kind }
                if id.contains("#") { return .function }
                if id.contains("/") || id.contains(".") { return .file }
                return .unknown
            }()
            return GraphNode(
                id: id,
                label: label,
                kind: inferredKind,
                language: string(raw["language"]) ?? string(raw["lang"]),
                sourceFile: string(raw["source_file"]) ?? string(raw["file"]) ?? (inferredKind == .file ? id : nil),
                sourceLocation: string(raw["source_location"]) ?? string(raw["span"]),
                community: int(raw["community"]) ?? 0,
                lineCount: int(raw["line_count"]) ?? int(raw["loc"]) ?? lineSpan(raw) ?? 1,
                attributes: stringAttributes(raw)
            )
        }

        let edges: [GraphEdge] = rawEdges.compactMap { raw in
            guard let source = string(raw["source"]), let target = string(raw["target"]) else { return nil }
            return GraphEdge(
                source: source,
                target: target,
                relation: RelationKind.infer(from: string(raw["relation"]) ?? string(raw["kind"])),
                confidence: EvidenceConfidence.infer(from: string(raw["confidence"]))
            )
        }

        GraphAnalytics.applyDegrees(to: &nodes, edges: edges)
        let communities = GraphAnalytics.communities(from: nodes)
        let stats = GraphAnalytics.stats(
            repositoryName: string(root["repository"]) ?? "Imported graph",
            nodes: nodes,
            edges: edges,
            buildMilliseconds: 0
        )

        return RepoGraph(
            repositoryName: string(root["name"]) ?? URL(fileURLWithPath: string(root["repository"]) ?? "graph").lastPathComponent,
            revision: string(root["revision"]),
            nodes: nodes,
            edges: edges,
            stats: stats,
            godNodes: GraphAnalytics.godNodes(from: nodes),
            communities: communities,
            modules: GraphAnalytics.modules(from: nodes, edges: edges),
            endpoints: GraphAnalytics.endpoints(from: nodes),
            truncatedToTopFiles: nil,
            health: health(root["health"] as? [String: Any]),
            architecture: architecture(root["architecture"] as? [String: Any])
        )
    }

    static func encode(_ graph: RepoGraph) throws -> Data {
        var payload: [String: Any] = [
            "name": graph.repositoryName,
            "nodes": graph.nodes.map { node -> [String: Any] in
                var item: [String: Any] = [
                    "id": node.id,
                    "label": node.label,
                    "kind": node.kind.rawValue,
                    "community": node.community,
                    "in_degree": node.inDegree,
                    "out_degree": node.outDegree,
                    "line_count": node.lineCount
                ]
                if let language = node.language { item["language"] = language }
                if let sourceFile = node.sourceFile { item["source_file"] = sourceFile }
                if let sourceLocation = node.sourceLocation { item["source_location"] = sourceLocation }
                return item
            },
            "links": graph.edges.map { edge in
                [
                    "source": edge.source,
                    "target": edge.target,
                    "relation": edge.relation.rawValue,
                    "confidence": edge.confidence.rawValue
                ]
            }
        ]
        if let revision = graph.revision {
            payload["revision"] = revision
        }
        if let health = graph.health {
            payload["health"] = healthPayload(health)
        }
        if let architecture = graph.architecture {
            payload["architecture"] = architecturePayload(architecture)
        }
        return try JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys])
    }

    private static func health(_ raw: [String: Any]?) -> RepoHealth? {
        guard let raw, let status = string(raw["status"]) else { return nil }
        let dependencies = raw["dependencies"] as? [String: Any]
        let runtime = raw["runtime"] as? [String: Any]
        let tests = raw["tests"] as? [String: Any]
        return RepoHealth(
            status: status,
            reason: string(raw["reason"]) ?? "",
            dependencies: facet(dependencies, declared: true),
            runtime: facet(runtime, declared: false),
            testsStatus: string(tests?["status"]) ?? "NOT_MEASURED",
            testsReason: string(tests?["reason"]) ?? "",
            cycles: int(raw["cycles"]) ?? 0,
            diagnostics: int(raw["diagnostics"]) ?? 0
        )
    }

    private static func facet(_ raw: [String: Any]?, declared: Bool) -> HealthFacet {
        let findings = (raw?["findings"] as? [[String: Any]] ?? []).map { item in
            HealthFinding(
                severity: string(item["severity"]) ?? "low",
                rule: string(item["rule"]) ?? "",
                message: string(item["message"]) ?? "",
                file: string(item["file"]) ?? "",
                line: int(item["line"]),
                package: string(item["package"]) ?? ""
            )
        }
        return HealthFacet(
            status: string(raw?["status"]) ?? "UNAVAILABLE",
            declared: declared ? (int(raw?["declared"]) ?? 0) : 0,
            filesScanned: declared ? 0 : (int(raw?["files_scanned"]) ?? 0),
            findingsTotal: int(raw?["findings_total"]) ?? findings.count,
            findings: findings
        )
    }

    private static func architecture(_ raw: [String: Any]?) -> RepoArchitecture? {
        guard let raw, string(raw["contract_state"]) != nil || string(raw["status"]) != nil else { return nil }
        let components = (raw["components"] as? [[String: Any]] ?? []).map { item in
            ArchitectureComponent(path: string(item["path"]) ?? "", files: int(item["files"]) ?? 0)
        }
        let packages = (raw["packages"] as? [[String: Any]] ?? []).compactMap { item -> ArchitecturePackage? in
            let name = string(item["name"]) ?? ""
            guard !name.isEmpty else { return nil }
            return ArchitecturePackage(
                name: name,
                path: string(item["path"]) ?? "",
                ecosystem: string(item["ecosystem"]) ?? ""
            )
        }
        let coupling = (raw["coupling"] as? [[String: Any]] ?? []).compactMap { item -> ArchitectureCoupling? in
            guard let from = string(item["from"]), let to = string(item["to"]) else { return nil }
            return ArchitectureCoupling(
                from: from,
                to: to,
                relation: string(item["relation"]) ?? "",
                occurrences: int(item["occurrences"]) ?? 0
            )
        }
        let hypotheses = (raw["hypotheses"] as? [[String: Any]] ?? []).compactMap { item -> ArchitectureHypothesis? in
            guard let name = string(item["name"]) else { return nil }
            return ArchitectureHypothesis(
                name: name,
                status: string(item["status"]) ?? "",
                dimension: string(item["dimension"]) ?? ""
            )
        }
        let violations = (raw["violation_samples"] as? [[String: Any]] ?? []).compactMap { item -> ArchitectureViolation? in
            guard let rule = string(item["rule"]) else { return nil }
            return ArchitectureViolation(rule: rule, detail: string(item["detail"]) ?? "")
        }
        return RepoArchitecture(
            contractState: string(raw["contract_state"]) ?? "NOT_CONFIGURED",
            enforceable: (raw["enforceable"] as? Bool) ?? false,
            violations: int(raw["violations"]) ?? violations.count,
            violationSamples: violations,
            status: string(raw["status"]) ?? "",
            componentsTotal: int(raw["components_total"]) ?? components.count,
            components: components,
            packagesTotal: int(raw["packages_total"]) ?? packages.count,
            packages: packages,
            edgesTotal: int(raw["edges_total"]) ?? 0,
            coupling: coupling,
            cyclesTotal: int(raw["cycles_total"]) ?? 0,
            hypotheses: hypotheses,
            reason: string(raw["reason"]) ?? ""
        )
    }

    private static func healthPayload(_ health: RepoHealth) -> [String: Any] {
        [
            "status": health.status,
            "reason": health.reason,
            "dependencies": facetPayload(health.dependencies, declared: true),
            "runtime": facetPayload(health.runtime, declared: false),
            "tests": ["status": health.testsStatus, "reason": health.testsReason],
            "cycles": health.cycles,
            "diagnostics": health.diagnostics
        ]
    }

    private static func facetPayload(_ facet: HealthFacet, declared: Bool) -> [String: Any] {
        var payload: [String: Any] = [
            "status": facet.status,
            "findings_total": facet.findingsTotal,
            "findings": facet.findings.map { finding -> [String: Any] in
                var item: [String: Any] = [
                    "severity": finding.severity,
                    "rule": finding.rule,
                    "message": finding.message,
                    "file": finding.file,
                    "package": finding.package
                ]
                if let line = finding.line { item["line"] = line }
                return item
            }
        ]
        if declared {
            payload["declared"] = facet.declared
        } else {
            payload["files_scanned"] = facet.filesScanned
        }
        return payload
    }

    private static func architecturePayload(_ architecture: RepoArchitecture) -> [String: Any] {
        [
            "contract_state": architecture.contractState,
            "enforceable": architecture.enforceable,
            "violations": architecture.violations,
            "violation_samples": architecture.violationSamples.map {
                ["rule": $0.rule, "detail": $0.detail]
            },
            "status": architecture.status,
            "components_total": architecture.componentsTotal,
            "components": architecture.components.map { ["path": $0.path, "files": $0.files] },
            "packages_total": architecture.packagesTotal,
            "packages": architecture.packages.map {
                ["name": $0.name, "path": $0.path, "ecosystem": $0.ecosystem]
            },
            "edges_total": architecture.edgesTotal,
            "coupling": architecture.coupling.map {
                ["from": $0.from, "to": $0.to, "relation": $0.relation, "occurrences": $0.occurrences]
            },
            "cycles_total": architecture.cyclesTotal,
            "hypotheses": architecture.hypotheses.map {
                ["name": $0.name, "status": $0.status, "dimension": $0.dimension]
            },
            "reason": architecture.reason
        ]
    }

    private static func string(_ value: Any?) -> String? {
        if let value = value as? String, !value.isEmpty { return value }
        if let value = value as? NSNumber { return value.stringValue }
        return nil
    }

    private static func lineSpan(_ raw: [String: Any]) -> Int? {
        guard let start = lineNumber(string(raw["source_location"])),
              let end = lineNumber(string(raw["source_end"]))
        else { return nil }
        return max(1, end - start + 1)
    }

    private static func lineNumber(_ value: String?) -> Int? {
        guard let value else { return nil }
        let digits = value.drop(while: { !$0.isNumber })
        return Int(digits.prefix(while: \.isNumber))
    }

    private static func stringAttributes(_ raw: [String: Any]) -> [String: String] {
        var attributes: [String: String] = [:]
        for key in ["method", "path", "spec"] {
            if let value = string(raw[key]) {
                attributes[key] = value
            }
        }
        return attributes
    }

    private static func int(_ value: Any?) -> Int? {
        if let value = value as? Int { return value }
        if let value = value as? NSNumber { return value.intValue }
        if let value = value as? String { return Int(value) }
        return nil
    }
}

enum GraphJSONError: LocalizedError {
    case notAnObject
    case empty

    var errorDescription: String? {
        switch self {
        case .notAnObject: "The file is not a Weavatrix graph object."
        case .empty: "The graph file has no nodes."
        }
    }
}
