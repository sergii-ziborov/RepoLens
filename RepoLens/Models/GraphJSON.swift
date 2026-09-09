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
                lineCount: int(raw["line_count"]) ?? int(raw["loc"]) ?? 1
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
            truncatedToTopFiles: nil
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
        return try JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys])
    }

    private static func string(_ value: Any?) -> String? {
        if let value = value as? String, !value.isEmpty { return value }
        if let value = value as? NSNumber { return value.stringValue }
        return nil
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
