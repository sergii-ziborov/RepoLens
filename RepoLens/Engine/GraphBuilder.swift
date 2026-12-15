import Foundation

struct GraphBuildProgress: Sendable {
    var phase: String
    var fraction: Double
}

enum GraphBuilder {
    static func build(
        name: String,
        root: URL,
        onProgress: (@Sendable (GraphBuildProgress) -> Void)? = nil
    ) throws -> RepoGraph {
        let started = Date()
        onProgress?(GraphBuildProgress(phase: "Analyzing on device", fraction: 0.15))
        let data = try WeavatrixDevice.analyze(root: root)
        onProgress?(GraphBuildProgress(phase: "Mapping evidence", fraction: 0.8))
        return try WeavatrixEngineGraph.make(
            data: data,
            name: name,
            root: root,
            buildMilliseconds: Date().timeIntervalSince(started) * 1000
        )
    }

    static func build(
        name: String,
        files: [ScannedFile],
        truncated: Bool = false,
        started: Date = Date(),
        onProgress: (@Sendable (GraphBuildProgress) -> Void)? = nil
    ) -> RepoGraph {
        var nodes: [GraphNode] = []
        var edges: [GraphEdge] = []
        var seen = Set<String>()

        func add(_ node: GraphNode) {
            if seen.insert(node.id).inserted {
                nodes.append(node)
            }
        }

        let repoID = "repo:\(name)"
        add(GraphNode(id: repoID, label: name, kind: .repository, language: nil, sourceFile: nil))

        var packageIDs = Set<String>()
        for file in files {
            let parts = file.relativePath.split(separator: "/").dropLast()
            var cursor = ""
            var parent = repoID
            for part in parts {
                cursor = cursor.isEmpty ? String(part) : cursor + "/" + part
                if packageIDs.insert(cursor).inserted {
                    add(GraphNode(id: "pkg:\(cursor)", label: String(part), kind: .package, sourceFile: cursor))
                    edges.append(GraphEdge(source: parent, target: "pkg:\(cursor)", relation: .contains))
                }
                parent = "pkg:\(cursor)"
            }
            let loc = max(1, file.source.split(separator: "\n", omittingEmptySubsequences: false).count)
            add(
                GraphNode(
                    id: file.relativePath,
                    label: URL(fileURLWithPath: file.relativePath).lastPathComponent,
                    kind: .file,
                    language: file.language == .unknown ? nil : file.language.rawValue,
                    sourceFile: file.relativePath,
                    sourceLocation: "L1",
                    lineCount: loc
                )
            )
            edges.append(GraphEdge(source: parent, target: file.relativePath, relation: .contains))
        }

        onProgress?(GraphBuildProgress(phase: "Parsing symbols", fraction: 0.45))

        var extractions: [String: FileExtraction] = [:]
        var symbolsByName: [String: [String]] = [:]
        for file in files {
            let extraction = SourceExtractor.extract(path: file.relativePath, source: file.source, language: file.language)
            extractions[file.relativePath] = extraction
            let totalLines = max(1, file.source.split(separator: "\n", omittingEmptySubsequences: false).count)
            let extractedSymbols = (extraction.symbols + extraction.headings).enumerated().sorted {
                $0.element.line == $1.element.line ? $0.offset < $1.offset : $0.element.line < $1.element.line
            }
            for (index, item) in extractedSymbols.enumerated() {
                let symbol = item.element
                let nextLine = extractedSymbols.dropFirst(index + 1)
                    .first(where: { $0.element.line > symbol.line })?.element.line
                    ?? totalLines + 1
                let symbolLines = max(1, nextLine - symbol.line)
                let id = symbolID(file: file.relativePath, name: symbol.name, line: symbol.line)
                add(
                    GraphNode(
                        id: id,
                        label: (symbol.kind == .function || symbol.kind == .method) ? "\(symbol.name)()" : symbol.name,
                        kind: symbol.kind,
                        language: file.language == .unknown ? nil : file.language.rawValue,
                        sourceFile: file.relativePath,
                        sourceLocation: "L\(symbol.line)",
                        lineCount: symbolLines
                    )
                )
                edges.append(GraphEdge(source: file.relativePath, target: id, relation: .contains))
                symbolsByName[symbol.name, default: []].append(id)
            }
            for endpoint in extraction.endpoints {
                let id = "\(file.relativePath)#\(endpoint.method)@\(endpoint.line)"
                add(
                    GraphNode(
                        id: id,
                        label: "\(endpoint.method) \(endpoint.path)",
                        kind: .endpoint,
                        language: file.language.rawValue,
                        sourceFile: file.relativePath,
                        sourceLocation: "L\(endpoint.line)",
                        attributes: ["method": endpoint.method, "path": endpoint.path]
                    )
                )
                edges.append(GraphEdge(source: file.relativePath, target: id, relation: .exposes))
            }
        }

        onProgress?(GraphBuildProgress(phase: "Resolving imports", fraction: 0.7))

        let fileSet = Set(files.map(\.relativePath))
        for file in files {
            guard let extraction = extractions[file.relativePath] else { continue }
            for item in extraction.imports {
                if item.isRelative, let resolved = resolveRelative(from: file.relativePath, spec: item.spec, files: fileSet) {
                    edges.append(GraphEdge(source: file.relativePath, target: resolved, relation: .imports, confidence: .resolved))
                } else if let local = resolveLocalModule(spec: item.spec, files: fileSet) {
                    edges.append(GraphEdge(source: file.relativePath, target: local, relation: .imports, confidence: .resolved))
                } else {
                    let externalID = "ext:\(item.spec)"
                    add(
                        GraphNode(
                            id: externalID,
                            label: item.spec,
                            kind: .external,
                            attributes: ["spec": item.spec]
                        )
                    )
                    edges.append(GraphEdge(source: file.relativePath, target: externalID, relation: .imports, confidence: .extracted))
                }
            }

            let localSymbolNames = Set((extraction.symbols).map(\.name))
            for call in extraction.calls {
                if localSymbolNames.contains(call.name),
                   let target = symbolsByName[call.name]?.first(where: { $0.hasPrefix(file.relativePath + "#") }) {
                    let sourceID = extraction.symbols.first.map { symbolID(file: file.relativePath, name: $0.name, line: $0.line) } ?? file.relativePath
                    edges.append(GraphEdge(source: sourceID, target: target, relation: .calls, confidence: .resolved))
                } else if let candidates = symbolsByName[call.name], candidates.count == 1, let target = candidates.first {
                    edges.append(GraphEdge(source: file.relativePath, target: target, relation: .calls, confidence: .inferred))
                }
            }
        }

        onProgress?(GraphBuildProgress(phase: "Communities", fraction: 0.88))

        GraphAnalytics.applyDegrees(to: &nodes, edges: edges)
        GraphAnalytics.assignCommunities(to: &nodes, edges: edges)
        let elapsed = Date().timeIntervalSince(started) * 1000
        let stats = GraphAnalytics.stats(repositoryName: name, nodes: nodes, edges: edges, buildMilliseconds: elapsed, truncated: truncated)

        return RepoGraph(
            repositoryName: name,
            revision: nil,
            nodes: nodes,
            edges: uniqueEdges(edges),
            stats: stats,
            godNodes: GraphAnalytics.godNodes(from: nodes),
            communities: GraphAnalytics.communities(from: nodes),
            modules: GraphAnalytics.modules(from: nodes, edges: edges),
            endpoints: GraphAnalytics.endpoints(from: nodes),
            truncatedToTopFiles: truncated ? files.count : nil,
            health: nil,
            architecture: nil
        )
    }

    static func symbolID(file: String, name: String, line: Int) -> String {
        "\(file)#\(name)@\(line)"
    }

    static func resolveRelative(from file: String, spec: String, files: Set<String>) -> String? {
        var parts = file.split(separator: "/").map(String.init)
        if !parts.isEmpty { parts.removeLast() }
        for part in spec.split(separator: "/").map(String.init) {
            if part == "." || part.isEmpty { continue }
            if part == ".." {
                if !parts.isEmpty { parts.removeLast() }
                continue
            }
            parts.append(part)
        }
        let base = parts.joined(separator: "/")
        return candidatePaths(base).first(where: { files.contains($0) })
    }

    static func resolveLocalModule(spec: String, files: Set<String>) -> String? {
        let cleaned = spec.replacingOccurrences(of: ".", with: "/").replacingOccurrences(of: ":", with: "/")
        let candidates = candidatePaths(cleaned) + files.filter { $0.contains("/\(cleaned).") || $0.hasSuffix("/\(cleaned)") }
        return candidates.first(where: { files.contains($0) })
    }

    private static func candidatePaths(_ base: String) -> [String] {
        let extensions = ["", ".swift", ".ts", ".tsx", ".js", ".jsx", ".py", ".go", ".rs", ".java", ".kt", ".cs"]
        var paths = extensions.map { base + $0 }
        paths.append(contentsOf: ["index.ts", "index.js", "index.tsx", "mod.rs", "__init__.py"].map { "\(base)/\($0)" })
        return paths
    }

    private static func uniqueEdges(_ edges: [GraphEdge]) -> [GraphEdge] {
        var seen = Set<String>()
        return edges.filter { seen.insert($0.id).inserted }
    }
}
