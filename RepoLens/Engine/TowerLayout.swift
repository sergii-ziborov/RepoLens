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
}

struct TowerPlate: Hashable, Sendable, Identifiable {
    var id: String { name }
    var name: String
    var cx: Float
    var cz: Float
    var half: Float
}

struct TowerSnapshot: Hashable, Sendable {
    var towers: [Tower]
    var plates: [TowerPlate]
    var truncated: Bool
}

enum TowerLayout {
    static let heightPerLoc: Float = 0.085
    static let segmentGap: Float = 0.35
    static let pillarWidth: Float = 2.6
    static let fileSpacing: Float = 16
    static let tileSpacing: Float = 72
    static let moduleColumns = 3

    static func layout(graph: RepoGraph, colorMode: ColorMode) -> TowerSnapshot {
        let files = graph.files().sorted { $0.id < $1.id }
        let symbols = Dictionary(grouping: graph.nodes.filter(\.kind.isSymbol)) { $0.sourceFile ?? "" }

        var grouped: [String: [GraphNode]] = [:]
        for file in files {
            let module = file.sourceFile?.split(separator: "/").first.map(String.init) ?? "(root)"
            grouped[module, default: []].append(file)
        }
        let moduleNames = grouped.keys.sorted()
        var plates: [TowerPlate] = []
        var towers: [Tower] = []

        for (index, name) in moduleNames.enumerated() {
            let members = grouped[name] ?? []
            let cols = max(1, Int(ceil(sqrt(Double(members.count)))))
            let rows = max(1, Int(ceil(Double(members.count) / Double(cols))))
            let half = max(10, Float(max(cols, rows)) * fileSpacing * 0.55 + 6)
            let col = index % moduleColumns
            let row = index / moduleColumns
            let cx = Float(col) * tileSpacing
            let cz = Float(row) * tileSpacing
            plates.append(TowerPlate(name: name, cx: cx, cz: cz, half: half))

            for (fileIndex, file) in members.enumerated() {
                let fx = Float(fileIndex % cols)
                let fz = Float(fileIndex / cols)
                let x = cx + (fx - Float(cols - 1) / 2) * fileSpacing * 0.7
                let z = cz + (fz - Float(rows - 1) / 2) * fileSpacing * 0.7
                let fileSymbols = (symbols[file.id] ?? []).sorted { $0.sourceLocation ?? "" < $1.sourceLocation ?? "" }
                var segments: [TowerSegment] = []
                if fileSymbols.isEmpty {
                    segments.append(
                        TowerSegment(
                            id: file.id,
                            label: file.label,
                            height: compressedHeight(file.lineCount),
                            color: color(for: file, mode: colorMode)
                        )
                    )
                } else {
                    for symbol in fileSymbols.prefix(40) {
                        segments.append(
                            TowerSegment(
                                id: symbol.id,
                                label: symbol.label,
                                height: max(0.35, compressedHeight(symbol.lineCount)),
                                color: color(for: symbol, mode: colorMode)
                            )
                        )
                    }
                }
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
                        isExternal: false
                    )
                )
            }
        }

        let externals = graph.nodes.filter { $0.kind == .external }.sorted { $0.degree > $1.degree }.prefix(24)
        let minX = plates.map { $0.cx - $0.half }.min() ?? -40
        for (index, node) in externals.enumerated() {
            towers.append(
                Tower(
                    id: node.id,
                    label: node.label,
                    x: minX - 28,
                    z: Float(index) * 10 - Float(externals.count) * 5,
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
                    isExternal: true
                )
            )
        }

        if !graph.endpoints.isEmpty {
            let items = graph.endpoints.prefix(40)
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
                    isExternal: true
                )
            )
        }

        return TowerSnapshot(towers: towers, plates: plates, truncated: files.count > 900)
    }

    static func compressedHeight(_ loc: Int) -> Float {
        let lines = Float(max(0, loc))
        let soft: Float = 100
        let k: Float = 600
        let effective = lines <= soft ? lines : soft + (lines - soft) / (1 + (lines - soft) / k)
        return max(0.6, effective * heightPerLoc)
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
