import Foundation
import simd

struct LayoutNode: Hashable, Sendable {
    var id: String
    var position: SIMD3<Float>
    var radius: Float
    var colorModeValue: SIMD3<Float>
    var community: Int
    var kind: NodeKind
    var language: String?
    var label: String
    var degree: Int
}

struct LayoutEdge: Hashable, Sendable {
    var source: String
    var target: String
    var relation: RelationKind
}

struct LayoutSnapshot: Hashable, Sendable {
    var nodes: [LayoutNode]
    var edges: [LayoutEdge]
    var truncated: Bool
}

enum ForceLayout {
    static func layout(
        graph: RepoGraph,
        layer: GraphLayer,
        colorMode: ColorMode,
        selectedID: String?,
        iterations: Int = 55
    ) -> LayoutSnapshot {
        let seedNodes: [GraphNode]
        switch layer {
        case .overview:
            seedNodes = graph.overviewNodes(limit: 900).filter { $0.kind != .repository }
        case .symbols:
            if let selectedID, let selected = graph.node(selectedID) {
                let focusFile = selected.sourceFile ?? selected.id
                seedNodes = graph.nodes.filter { node in
                    node.id == selectedID
                        || node.sourceFile == focusFile
                        || node.id == focusFile
                        || graph.neighbors(of: selectedID).contains(node.id)
                }
            } else {
                seedNodes = graph.nodes.filter { $0.kind.isSymbol || $0.kind == .file }.prefix(700).map { $0 }
            }
        }

        let ids = Set(seedNodes.map(\.id))
        let layoutEdges = graph.edges.filter { edge in
            ids.contains(edge.source) && ids.contains(edge.target) && !edge.relation.isStructural
        }

        var positions: [String: SIMD3<Float>] = [:]
        let communities = Dictionary(grouping: seedNodes, by: \.community)
        let communityCenters = communityCenters(count: max(communities.count, 1))
        var communityIndex: [Int: Int] = [:]
        for (index, key) in communities.keys.sorted().enumerated() {
            communityIndex[key] = index
        }

        for node in seedNodes {
            let center = communityCenters[communityIndex[node.community] ?? 0]
            let jitter = SIMD3<Float>(hashUnit(node.id, 1), hashUnit(node.id, 2), hashUnit(node.id, 3)) * 8
            positions[node.id] = center + jitter
        }

        let repulsion: Float = 18
        let attraction: Float = 0.045
        let damping: Float = 0.86
        var velocities: [String: SIMD3<Float>] = Dictionary(uniqueKeysWithValues: seedNodes.map { ($0.id, .zero) })

        let nodeList = seedNodes
        for _ in 0..<iterations {
            var forces: [String: SIMD3<Float>] = Dictionary(uniqueKeysWithValues: nodeList.map { ($0.id, .zero) })
            for i in 0..<nodeList.count {
                for j in (i + 1)..<nodeList.count {
                    let a = nodeList[i]
                    let b = nodeList[j]
                    guard let pa = positions[a.id], let pb = positions[b.id] else { continue }
                    var delta = pa - pb
                    let dist = max(simd_length(delta), 0.35)
                    delta /= dist
                    var strength = repulsion / (dist * dist)
                    if a.community == b.community { strength *= 0.55 }
                    let force = delta * strength
                    forces[a.id, default: .zero] += force
                    forces[b.id, default: .zero] -= force
                }
            }
            for edge in layoutEdges {
                guard let pa = positions[edge.source], let pb = positions[edge.target] else { continue }
                var delta = pb - pa
                let dist = simd_length(delta)
                if dist < 0.0001 { continue }
                delta /= dist
                let spring = (dist - 7) * attraction
                let force = delta * spring
                forces[edge.source, default: .zero] += force
                forces[edge.target, default: .zero] -= force
            }
            for node in nodeList {
                if let index = communityIndex[node.community] {
                    let center = communityCenters[index]
                    if let position = positions[node.id] {
                        forces[node.id, default: .zero] += (center - position) * 0.012
                    }
                }
                var velocity = (velocities[node.id] ?? .zero) + (forces[node.id] ?? .zero)
                velocity *= damping
                velocities[node.id] = velocity
                positions[node.id, default: .zero] += velocity
            }
        }

        let maxDegree = max(nodeList.map(\.degree).max() ?? 1, 1)
        let layoutNodes = nodeList.map { node in
            let radius = 0.35 + (Float(node.degree) / Float(maxDegree)) * 1.4
            return LayoutNode(
                id: node.id,
                position: positions[node.id] ?? .zero,
                radius: radius,
                colorModeValue: color(for: node, mode: colorMode, maxDegree: maxDegree),
                community: node.community,
                kind: node.kind,
                language: node.language,
                label: node.label,
                degree: node.degree
            )
        }

        return LayoutSnapshot(
            nodes: layoutNodes,
            edges: layoutEdges.map { LayoutEdge(source: $0.source, target: $0.target, relation: $0.relation) },
            truncated: graph.files().count > seedNodes.filter { $0.kind == .file }.count
        )
    }

    private static func communityCenters(count: Int) -> [SIMD3<Float>] {
        (0..<count).map { index in
            let golden = Float.pi * (3 - sqrt(5))
            let y = 1 - (Float(index) / Float(max(count - 1, 1))) * 2
            let radius = sqrt(max(1 - y * y, 0))
            let theta = golden * Float(index)
            return SIMD3(cos(theta) * radius, y, sin(theta) * radius) * 28
        }
    }

    private static func color(for node: GraphNode, mode: ColorMode, maxDegree: Int) -> SIMD3<Float> {
        switch mode {
        case .language:
            return LensTheme.languageColor(node.language).simd
        case .community:
            return LensTheme.communityColor(node.community).simd
        case .kind:
            return LensTheme.kindColor(node.kind).simd
        case .degree:
            let t = Float(node.degree) / Float(max(maxDegree, 1))
            return SIMD3(0.3 + t * 0.7, 0.85 - t * 0.6, 1.0 - t * 0.7)
        }
    }

    private static func hashUnit(_ value: String, _ salt: Int) -> Float {
        var hash: UInt64 = 5381
        for byte in value.utf8 {
            hash = ((hash << 5) &+ hash) &+ UInt64(byte)
        }
        hash = hash &+ UInt64(salt) &* 2654435761
        let mixed = Double((hash % 10_000)) / 10_000
        return Float(mixed * 2 - 1)
    }
}
