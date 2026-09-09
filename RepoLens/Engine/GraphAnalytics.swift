import Foundation

enum GraphAnalytics {
    static func applyDegrees(to nodes: inout [GraphNode], edges: [GraphEdge]) {
        var incoming: [String: Int] = [:]
        var outgoing: [String: Int] = [:]
        for edge in edges where !edge.relation.isStructural {
            outgoing[edge.source, default: 0] += 1
            incoming[edge.target, default: 0] += 1
        }
        for index in nodes.indices {
            nodes[index].inDegree = incoming[nodes[index].id] ?? 0
            nodes[index].outDegree = outgoing[nodes[index].id] ?? 0
        }
    }

    static func assignCommunities(to nodes: inout [GraphNode], edges: [GraphEdge]) {
        var parent: [String: String] = Dictionary(uniqueKeysWithValues: nodes.map { ($0.id, $0.id) })
        func find(_ id: String) -> String {
            var current = id
            var seen: [String] = []
            while parent[current] != current {
                seen.append(current)
                current = parent[current] ?? current
                if seen.count > 10_000 { break }
            }
            for item in seen { parent[item] = current }
            return current
        }
        func union(_ a: String, _ b: String) {
            let pa = find(a)
            let pb = find(b)
            if pa < pb {
                parent[pb] = pa
            } else if pb < pa {
                parent[pa] = pb
            }
        }
        for edge in edges where edge.relation == .imports || edge.relation == .calls || edge.relation == .references {
            union(edge.source, edge.target)
        }
        var roots: [String: Int] = [:]
        var next = 0
        for index in nodes.indices {
            let root = find(nodes[index].id)
            if roots[root] == nil {
                roots[root] = next
                next += 1
            }
            nodes[index].community = roots[root] ?? 0
        }
    }

    static func communities(from nodes: [GraphNode]) -> [GraphCommunity] {
        let grouped = Dictionary(grouping: nodes.filter { $0.kind == .file || $0.kind.isSymbol }, by: \.community)
        return grouped.map { id, members in
            let languages = Dictionary(grouping: members.compactMap(\.language), by: { $0 })
                .sorted { $0.value.count > $1.value.count }
                .map(\.key)
            let files = members.filter { $0.kind == .file }
            let label = files.max(by: { $0.degree < $1.degree })?.sourceFile.map {
                $0.split(separator: "/").first.map(String.init) ?? $0
            } ?? "Community \(id)"
            return GraphCommunity(
                id: id,
                size: members.count,
                label: label,
                languages: Array(languages.prefix(4)),
                sample: files.prefix(5).map(\.label)
            )
        }
        .sorted { $0.size > $1.size }
    }

    static func godNodes(from nodes: [GraphNode], top: Int = 20) -> [GodNode] {
        nodes
            .filter { $0.kind == .file || $0.kind.isSymbol }
            .sorted { $0.degree > $1.degree }
            .prefix(top)
            .map {
                GodNode(
                    id: $0.id,
                    label: $0.label,
                    kind: $0.kind,
                    language: $0.language,
                    degree: $0.degree,
                    inDegree: $0.inDegree,
                    outDegree: $0.outDegree
                )
            }
    }

    static func modules(from nodes: [GraphNode], edges: [GraphEdge]) -> [ModuleBucket] {
        let files = nodes.filter { $0.kind == .file }
        var buckets: [String: (files: Int, symbols: Int)] = [:]
        for file in files {
            let root = file.sourceFile?.split(separator: "/").first.map(String.init) ?? "(root)"
            var bucket = buckets[root] ?? (0, 0)
            bucket.files += 1
            buckets[root] = bucket
        }
        for node in nodes where node.kind.isSymbol {
            let root = node.sourceFile?.split(separator: "/").first.map(String.init) ?? "(root)"
            var bucket = buckets[root] ?? (0, 0)
            bucket.symbols += 1
            buckets[root] = bucket
        }
        let fileToModule: [String: String] = Dictionary(
            uniqueKeysWithValues: files.map { ($0.id, $0.sourceFile?.split(separator: "/").first.map(String.init) ?? "(root)") }
        )
        var internalCount: [String: Int] = [:]
        var externalCount: [String: Int] = [:]
        for edge in edges where edge.relation == .imports || edge.relation == .calls {
            let sourceModule = fileToModule[edge.source] ?? module(of: edge.source, fileToModule: fileToModule)
            let targetModule = fileToModule[edge.target] ?? module(of: edge.target, fileToModule: fileToModule)
            guard let sourceModule else { continue }
            if sourceModule == targetModule {
                internalCount[sourceModule, default: 0] += 1
            } else {
                externalCount[sourceModule, default: 0] += 1
            }
        }
        return buckets.map { path, counts in
            ModuleBucket(
                path: path,
                files: counts.files,
                symbols: counts.symbols,
                internalEdges: internalCount[path] ?? 0,
                externalEdges: externalCount[path] ?? 0
            )
        }
        .sorted { $0.files > $1.files }
    }

    static func endpoints(from nodes: [GraphNode]) -> [EndpointRecord] {
        nodes.filter { $0.kind == .endpoint }.map {
            EndpointRecord(
                id: $0.id,
                method: $0.attributes["method"] ?? $0.label.split(separator: " ").first.map(String.init) ?? "ANY",
                path: $0.attributes["path"] ?? $0.label,
                file: $0.sourceFile ?? "",
                line: $0.sourceLocation
            )
        }
        .sorted { $0.path < $1.path }
    }

    static func stats(
        repositoryName: String,
        nodes: [GraphNode],
        edges: [GraphEdge],
        buildMilliseconds: Double,
        truncated: Bool = false
    ) -> GraphStats {
        var languages: [String: Int] = [:]
        var kinds: [String: Int] = [:]
        var relations: [String: Int] = [:]
        for node in nodes {
            kinds[node.kind.rawValue, default: 0] += 1
            if let language = node.language, node.kind == .file {
                languages[language, default: 0] += 1
            }
        }
        for edge in edges {
            relations[edge.relation.rawValue, default: 0] += 1
        }
        return GraphStats(
            nodeCount: nodes.count,
            edgeCount: edges.count,
            fileCount: nodes.filter { $0.kind == .file }.count,
            symbolCount: nodes.filter(\.kind.isSymbol).count,
            languages: languages,
            kinds: kinds,
            relations: relations,
            buildMilliseconds: buildMilliseconds,
            truncatedFiles: truncated
        )
    }

    static func shortestPath(in graph: RepoGraph, from source: String, to target: String, maxHops: Int = 12) -> [String] {
        if source == target { return [source] }
        var queue: [String] = [source]
        var previous: [String: String] = [:]
        var visited: Set<String> = [source]
        var hops = 0
        while !queue.isEmpty, hops <= maxHops {
            let levelCount = queue.count
            for _ in 0..<levelCount {
                let current = queue.removeFirst()
                for neighbor in graph.neighbors(of: current, relations: [.imports, .calls, .references, .contains]) {
                    if visited.insert(neighbor).inserted {
                        previous[neighbor] = current
                        if neighbor == target {
                            return unwind(previous, source: source, target: target)
                        }
                        queue.append(neighbor)
                    }
                }
            }
            hops += 1
        }
        return []
    }

    private static func unwind(_ previous: [String: String], source: String, target: String) -> [String] {
        var path = [target]
        var cursor = target
        while cursor != source {
            guard let next = previous[cursor] else { return [] }
            path.append(next)
            cursor = next
        }
        return path.reversed()
    }

    private static func module(of id: String, fileToModule: [String: String]) -> String? {
        if let direct = fileToModule[id] { return direct }
        if let hash = id.firstIndex(of: "#") {
            return fileToModule[String(id[..<hash])]
        }
        return nil
    }
}
