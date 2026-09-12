import Foundation
import simd

struct TowerSegment: Hashable, Sendable {
    var id: String
    var label: String
    var height: Float
    var color: SIMD3<Float>
}

struct Tower: Hashable, Sendable, Identifiable {
    var id: String
    var label: String
    var x: Float
    var z: Float
    var width: Float
    var lineCount: Int
    var language: String?
    var kind: NodeKind
    var module: String
    var segments: [TowerSegment]
    var isExternal: Bool
    var isEntry: Bool
    var isDead: Bool
    var isDocument: Bool
}

struct TowerPlate: Hashable, Sendable, Identifiable {
    var id: String { name }
    var name: String
    var cx: Float
    var cz: Float
    var half: Float
}

struct TowerRoad: Hashable, Sendable, Identifiable {
    var id: String { "\(source)|\(relation.rawValue)|\(target)" }
    var source: String
    var target: String
    var relation: RelationKind
}

struct TowerSnapshot: Hashable, Sendable {
    var towers: [Tower]
    var plates: [TowerPlate]
    var roads: [TowerRoad]
    var truncated: Bool
}

enum TowerLayout {
    // Intentionally kept in sync with the original RepoLens Cyberboard.
    static let heightPerLoc: Float = 0.085
    static let segmentGap: Float = 0.45
    static let pillarWidth: Float = 2.6
    static let fileSpacing: Float = 16
    static let moduleGap: Float = 26
    static let maxVisibleFiles = 650
    static let maxSegmentsPerTower = 72
    static let maxRoads = 1_200

    static func layout(graph: RepoGraph, colorMode: ColorMode) -> TowerSnapshot {
        let allFiles = graph.files()
        let files = visibleFiles(from: allFiles)
        let visibleFileIDs = Set(files.map(\.id))
        let nodeByID = Dictionary(uniqueKeysWithValues: graph.nodes.map { ($0.id, $0) })
        let symbols = Dictionary(
            grouping: graph.nodes.filter { $0.kind.isSymbol && $0.kind != .endpoint }
        ) { $0.sourceFile ?? "" }

        var grouped: [String: [GraphNode]] = [:]
        for file in files {
            grouped[moduleName(for: file.sourceFile ?? file.id), default: []].append(file)
        }
        for name in grouped.keys {
            grouped[name]?.sort { $0.id < $1.id }
        }

        let moduleNames = grouped.keys.sorted()
        let moduleColumns = max(1, Int(ceil(sqrt(Double(moduleNames.count)))))
        let moduleRows = max(1, Int(ceil(Double(moduleNames.count) / Double(moduleColumns))))
        let largestHalf = moduleNames.map { name -> Float in
            let count = grouped[name]?.count ?? 0
            let grid = max(1, Int(ceil(sqrt(Double(count)))))
            return Float(grid) * fileSpacing / 2 + 4
        }.max() ?? 30
        let moduleCell = largestHalf * 2 + moduleGap

        let endpointFiles = Set(graph.endpoints.map(\.file))
        var connectivity: [String: Int] = [:]
        for edge in graph.edges where !edge.relation.isStructural {
            if let file = fileID(for: edge.source, nodes: nodeByID), visibleFileIDs.contains(file) {
                connectivity[file, default: 0] += 1
            }
            if let file = fileID(for: edge.target, nodes: nodeByID), visibleFileIDs.contains(file) {
                connectivity[file, default: 0] += 1
            }
        }

        var plates: [TowerPlate] = []
        var towers: [Tower] = []

        for (index, name) in moduleNames.enumerated() {
            let members = grouped[name] ?? []
            let grid = max(1, Int(ceil(sqrt(Double(members.count)))))
            let half = Float(grid) * fileSpacing / 2 + 4
            let col = index % moduleColumns
            let row = index / moduleColumns
            let cx = (Float(col) - Float(moduleColumns - 1) / 2) * moduleCell
            let cz = (Float(row) - Float(moduleRows - 1) / 2) * moduleCell
            plates.append(TowerPlate(name: name, cx: cx, cz: cz, half: half))

            for (fileIndex, file) in members.enumerated() {
                let fx = Float(fileIndex % grid)
                let fz = Float(fileIndex / grid)
                let x = cx + (fx - Float(grid - 1) / 2) * fileSpacing
                let z = cz + (fz - Float(grid - 1) / 2) * fileSpacing
                let document = isDocument(file.sourceFile ?? file.id)
                let fileSymbols = (symbols[file.id] ?? []).sorted {
                    sourceLine($0) == sourceLine($1) ? $0.id < $1.id : sourceLine($0) < sourceLine($1)
                }
                let segments = makeSegments(file: file, symbols: fileSymbols, colorMode: colorMode, document: document)
                let entry = endpointFiles.contains(file.id) || isEntryPath(file.sourceFile ?? file.id)

                towers.append(
                    Tower(
                        id: file.id,
                        label: file.label,
                        x: x,
                        z: z,
                        width: pillarWidth,
                        lineCount: file.lineCount,
                        language: file.language,
                        kind: .file,
                        module: name,
                        segments: segments,
                        isExternal: false,
                        isEntry: entry,
                        isDead: !entry && !document && (connectivity[file.id] ?? 0) == 0,
                        isDocument: document
                    )
                )
            }
        }

        let externalNodes = graph.nodes
            .filter { $0.kind == .external }
            .sorted { $0.degree == $1.degree ? $0.id < $1.id : $0.degree > $1.degree }
            .prefix(24)
        let minX = plates.map { $0.cx - $0.half }.min() ?? -40
        for (index, node) in externalNodes.enumerated() {
            towers.append(
                Tower(
                    id: node.id,
                    label: node.label,
                    x: minX - 28,
                    z: (Float(index) - Float(max(0, externalNodes.count - 1)) / 2) * 10,
                    width: 5.2,
                    lineCount: max(8, node.degree * 4),
                    language: node.language,
                    kind: .external,
                    module: "external",
                    segments: [
                        TowerSegment(
                            id: node.id,
                            label: node.label,
                            height: max(4, Float(node.degree) * 0.45 + 3),
                            color: LensTheme.kindColor(.external).simd
                        )
                    ],
                    isExternal: true,
                    isEntry: false,
                    isDead: false,
                    isDocument: false
                )
            )
        }

        if !graph.endpoints.isEmpty {
            let items = graph.endpoints.prefix(80)
            let segments = items.map { endpoint in
                TowerSegment(
                    id: endpoint.id,
                    label: "\(endpoint.method) \(endpoint.path)",
                    height: 1.8,
                    color: LensTheme.coral.simd
                )
            }
            let maxX = plates.map { $0.cx + $0.half }.max() ?? 40
            towers.append(
                Tower(
                    id: "ext:rest-api",
                    label: "REST API",
                    x: maxX + 28,
                    z: 0,
                    width: 6,
                    lineCount: graph.endpoints.count,
                    language: nil,
                    kind: .endpoint,
                    module: "api",
                    segments: segments,
                    isExternal: true,
                    isEntry: true,
                    isDead: false,
                    isDocument: false
                )
            )
        }

        let towerIDs = Set(towers.map(\.id))
        let roads = buildRoads(
            graph: graph,
            nodes: nodeByID,
            visibleFiles: visibleFileIDs,
            visibleTowers: towerIDs
        )

        return TowerSnapshot(
            towers: towers,
            plates: plates,
            roads: roads,
            truncated: allFiles.count > files.count
        )
    }

    static func compressedHeight(_ loc: Int) -> Float {
        let lines = Float(max(0, loc))
        let soft: Float = 100
        let k: Float = 600
        let effective = lines <= soft ? lines : soft + (lines - soft) / (1 + (lines - soft) / k)
        return max(0.6, effective * heightPerLoc)
    }

    private static func visibleFiles(from files: [GraphNode]) -> [GraphNode] {
        guard files.count > maxVisibleFiles else { return files.sorted { $0.id < $1.id } }
        return Array(
            files.sorted {
                if $0.degree != $1.degree { return $0.degree > $1.degree }
                if $0.lineCount != $1.lineCount { return $0.lineCount > $1.lineCount }
                return $0.id < $1.id
            }
            .prefix(maxVisibleFiles)
        )
        .sorted { $0.id < $1.id }
    }

    private static func makeSegments(
        file: GraphNode,
        symbols: [GraphNode],
        colorMode: ColorMode,
        document: Bool
    ) -> [TowerSegment] {
        if document || symbols.isEmpty {
            return [
                TowerSegment(
                    id: file.id,
                    label: file.label,
                    height: compressedHeight(document ? compressedDocumentLines(file.lineCount) : file.lineCount),
                    color: document ? SIMD3(0.32, 0.40, 0.48) : color(for: file, mode: colorMode)
                )
            ]
        }

        let visible = symbols.prefix(maxSegmentsPerTower - 1)
        var segments = visible.map { symbol in
            TowerSegment(
                id: symbol.id,
                label: symbol.label,
                height: compressedHeight(symbol.lineCount),
                color: color(for: symbol, mode: colorMode)
            )
        }
        if symbols.count > visible.count {
            let hidden = symbols.dropFirst(visible.count)
            segments.append(
                TowerSegment(
                    id: "\(file.id)#overflow",
                    label: "+\(hidden.count) symbols",
                    height: compressedHeight(hidden.reduce(0) { $0 + $1.lineCount }),
                    color: SIMD3(0.38, 0.55, 0.64)
                )
            )
        }
        return segments
    }

    private static func buildRoads(
        graph: RepoGraph,
        nodes: [String: GraphNode],
        visibleFiles: Set<String>,
        visibleTowers: Set<String>
    ) -> [TowerRoad] {
        let supported: Set<RelationKind> = [.imports, .calls, .references, .inherits, .implements, .exposes, .consumes, .reExports]
        var roads = Set<TowerRoad>()

        for edge in graph.edges where supported.contains(edge.relation) {
            let source = towerID(for: edge.source, nodes: nodes, visibleFiles: visibleFiles, visibleTowers: visibleTowers)
            var target = towerID(for: edge.target, nodes: nodes, visibleFiles: visibleFiles, visibleTowers: visibleTowers)
            if edge.relation == .exposes, nodes[edge.target]?.kind == .endpoint, visibleTowers.contains("ext:rest-api") {
                target = "ext:rest-api"
            }
            guard let source, let target, source != target else { continue }
            roads.insert(TowerRoad(source: source, target: target, relation: edge.relation))
        }

        let priority: [RelationKind: Int] = [
            .imports: 0, .calls: 1, .exposes: 2, .consumes: 3,
            .references: 4, .inherits: 5, .implements: 6, .reExports: 7
        ]
        return Array(roads)
            .sorted {
                let left = priority[$0.relation] ?? 99
                let right = priority[$1.relation] ?? 99
                if left != right { return left < right }
                return $0.id < $1.id
            }
            .prefix(maxRoads)
            .map { $0 }
    }

    private static func towerID(
        for id: String,
        nodes: [String: GraphNode],
        visibleFiles: Set<String>,
        visibleTowers: Set<String>
    ) -> String? {
        if visibleTowers.contains(id) { return id }
        guard let file = fileID(for: id, nodes: nodes), visibleFiles.contains(file) else { return nil }
        return file
    }

    private static func fileID(for id: String, nodes: [String: GraphNode]) -> String? {
        guard let node = nodes[id] else { return nil }
        if node.kind == .file { return node.id }
        return node.sourceFile
    }

    private static func moduleName(for path: String) -> String {
        let parts = path.split(separator: "/")
        return parts.count > 1 ? String(parts[0]) : "(root)"
    }

    private static func sourceLine(_ node: GraphNode) -> Int {
        Int((node.sourceLocation ?? "").drop(while: { !$0.isNumber })) ?? Int.max
    }

    private static func compressedDocumentLines(_ lines: Int) -> Int {
        min(44, max(6, Int((6 + log2(Double(max(1, lines)) + 1) * 4.5).rounded())))
    }

    private static func isDocument(_ path: String) -> Bool {
        let value = path.lowercased()
        return value.hasSuffix(".md") || value.hasSuffix(".mdx") || value.hasSuffix(".markdown")
            || value.hasSuffix(".rst") || value.hasSuffix(".adoc")
    }

    private static func isEntryPath(_ path: String) -> Bool {
        let normalized = path.lowercased()
        let basename = URL(fileURLWithPath: normalized).deletingPathExtension().lastPathComponent
        return ["index", "main", "server", "app", "cli", "bootstrap", "entry", "run", "manage", "wsgi", "asgi"].contains(basename)
            || normalized.contains("/cmd/") || normalized.hasPrefix("cmd/") || normalized.contains("/bin/") || normalized.hasPrefix("bin/")
    }

    private static func color(for node: GraphNode, mode: ColorMode) -> SIMD3<Float> {
        switch mode {
        case .language:
            return LensTheme.languageColor(node.language).simd
        case .community:
            return LensTheme.communityColor(node.community).simd
        case .kind:
            return LensTheme.kindColor(node.kind).simd
        case .degree:
            let t = min(1, Float(node.degree) / 20)
            return SIMD3(0.3 + t * 0.7, 0.85 - t * 0.6, 1.0 - t * 0.7)
        }
    }
}
