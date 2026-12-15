import Foundation

enum WeavatrixEngineError: LocalizedError {
    case engineFailed(String)

    var errorDescription: String? {
        switch self {
        case .engineFailed(let message):
            message
        }
    }
}

/// The bundled `weavatrix-rust` engine. It reads a directory on this device and returns a graph.
/// It does not contact a relay.
enum WeavatrixDevice {
    static func analyze(root: URL) throws -> Data {
        try root.path.withCString { pointer in
            guard let result = weavatrix_device_analyze(pointer) else {
                throw WeavatrixEngineError.engineFailed("The on-device engine returned no result.")
            }
            defer { weavatrix_device_free(result) }
            let text = String(cString: result)
            guard let data = text.data(using: .utf8) else {
                throw WeavatrixEngineError.engineFailed("The on-device engine returned text that is not UTF-8.")
            }
            return data
        }
    }

    static func version() -> String {
        guard let result = weavatrix_device_version() else { return "weavatrix-rust" }
        defer { weavatrix_device_free(result) }
        return String(cString: result)
    }
}

enum WeavatrixEngineGraph {
    static func make(data: Data, name: String, root: URL, buildMilliseconds: Double) throws -> RepoGraph {
        let object = try JSONSerialization.jsonObject(with: data)
        guard let rootObject = object as? [String: Any] else {
            throw GraphJSONError.notAnObject
        }
        if let message = rootObject["error"] as? String, rootObject["nodes"] == nil {
            throw WeavatrixEngineError.engineFailed(message)
        }
        let decoded = try GraphJSONCodec.decode(rootObject)
        return align(decoded, name: name, root: root, buildMilliseconds: buildMilliseconds)
    }

    /// Makes engine file ids match the relative paths the map and the source reader already use.
    private static func align(
        _ graph: RepoGraph,
        name: String,
        root: URL,
        buildMilliseconds: Double
    ) -> RepoGraph {
        let rootPath = root.path
        var idMap: [String: String] = [:]
        var nodes: [GraphNode] = graph.nodes.map { node in
            var node = node
            if let source = node.sourceFile {
                node.sourceFile = relative(source, root: rootPath)
            }
            guard node.kind == .file else { return node }
            let path = preferredFilePath(node)
            if node.id != path {
                idMap[node.id] = path
                node.id = path
            }
            node.sourceFile = path
            node.label = URL(fileURLWithPath: path).lastPathComponent
            return node
        }

        var seen = Set<String>()
        nodes = nodes.filter { seen.insert($0.id).inserted }
        for index in nodes.indices {
            guard nodes[index].kind != .file, let source = nodes[index].sourceFile else { continue }
            if let mapped = idMap[source] ?? idMap["file:\(source)"] {
                nodes[index].sourceFile = mapped
            }
        }

        var edges: [GraphEdge] = graph.edges.map { edge in
            GraphEdge(
                source: idMap[edge.source] ?? edge.source,
                target: idMap[edge.target] ?? edge.target,
                relation: edge.relation,
                confidence: edge.confidence
            )
        }
        addDirectoryPackages(nodes: &nodes, edges: &edges)

        var uniqueEdges: [GraphEdge] = []
        var edgeIDs = Set<String>()
        for edge in edges where edgeIDs.insert(edge.id).inserted {
            uniqueEdges.append(edge)
        }

        GraphAnalytics.applyDegrees(to: &nodes, edges: uniqueEdges)
        GraphAnalytics.assignCommunities(to: &nodes, edges: uniqueEdges)
        return RepoGraph(
            repositoryName: name,
            revision: graph.revision,
            nodes: nodes,
            edges: uniqueEdges,
            stats: GraphAnalytics.stats(
                repositoryName: name,
                nodes: nodes,
                edges: uniqueEdges,
                buildMilliseconds: buildMilliseconds
            ),
            godNodes: GraphAnalytics.godNodes(from: nodes),
            communities: GraphAnalytics.communities(from: nodes),
            modules: GraphAnalytics.modules(from: nodes, edges: uniqueEdges),
            endpoints: GraphAnalytics.endpoints(from: nodes),
            truncatedToTopFiles: nil,
            health: graph.health,
            architecture: graph.architecture
        )
    }

    private static func preferredFilePath(_ node: GraphNode) -> String {
        if let source = node.sourceFile, !source.isEmpty, !source.hasPrefix("/") {
            return source
        }
        if node.label.contains("/") || node.label.contains(".") {
            return node.label
        }
        if node.id.hasPrefix("file:") {
            return String(node.id.dropFirst("file:".count))
        }
        return node.sourceFile ?? node.label
    }

    private static func relative(_ path: String, root: String) -> String {
        let prefix = root.hasSuffix("/") ? root : root + "/"
        if path.hasPrefix(prefix) {
            return String(path.dropFirst(prefix.count))
        }
        return path
    }

    private static func addDirectoryPackages(nodes: inout [GraphNode], edges: inout [GraphEdge]) {
        let files = nodes.filter { $0.kind == .file }
        let repoID = nodes.first { $0.kind == .repository }?.id
        var packageIDs = Set(nodes.filter { $0.kind == .package }.map(\.id))
        for file in files {
            let path = file.sourceFile ?? file.id
            let parts = path.split(separator: "/").dropLast()
            var cursor = ""
            var parent = repoID
            for part in parts {
                cursor = cursor.isEmpty ? String(part) : cursor + "/" + part
                let id = "pkg:\(cursor)"
                if packageIDs.insert(id).inserted {
                    nodes.append(GraphNode(id: id, label: String(part), kind: .package, sourceFile: cursor))
                }
                if let parent {
                    edges.append(GraphEdge(source: parent, target: id, relation: .contains))
                }
                parent = id
            }
            if let parent {
                edges.append(GraphEdge(source: parent, target: file.id, relation: .contains))
            }
        }
    }
}

@_silgen_name("weavatrix_device_analyze")
private func weavatrix_device_analyze(_ root: UnsafePointer<CChar>?) -> UnsafeMutablePointer<CChar>?

@_silgen_name("weavatrix_device_version")
private func weavatrix_device_version() -> UnsafeMutablePointer<CChar>?

@_silgen_name("weavatrix_device_free")
func weavatrix_device_free(_ pointer: UnsafeMutablePointer<CChar>?)
