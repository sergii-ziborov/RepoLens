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
    private struct GridKey: Hashable, Comparable {
        var x: Int
        var y: Int
        var z: Int

        static func < (lhs: GridKey, rhs: GridKey) -> Bool {
            if lhs.x != rhs.x { return lhs.x < rhs.x }
            if lhs.y != rhs.y { return lhs.y < rhs.y }
            return lhs.z < rhs.z
        }
    }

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

        let nodeList = seedNodes
        let ids = Set(nodeList.map(\.id))
        let layoutEdges = graph.edges.filter { edge in
            ids.contains(edge.source) && ids.contains(edge.target) && !edge.relation.isStructural
        }
        let indexByID = Dictionary(uniqueKeysWithValues: nodeList.enumerated().map { ($0.element.id, $0.offset) })
        let edgePairs = layoutEdges.compactMap { edge -> (Int, Int)? in
            guard let source = indexByID[edge.source], let target = indexByID[edge.target] else { return nil }
            return (source, target)
        }

        let communities = Dictionary(grouping: nodeList, by: \.community)
        let communityCenters = communityCenters(count: max(communities.count, 1))
        var communityIndex: [Int: Int] = [:]
        for (index, key) in communities.keys.sorted().enumerated() {
            communityIndex[key] = index
        }

        var positions: [SIMD3<Float>] = []
        positions.reserveCapacity(nodeList.count)
        var nodeCommunityIndices: [Int] = []
        nodeCommunityIndices.reserveCapacity(nodeList.count)
        for node in nodeList {
            let centerIndex = communityIndex[node.community] ?? 0
            let center = communityCenters[communityIndex[node.community] ?? 0]
            let jitter = SIMD3<Float>(hashUnit(node.id, 1), hashUnit(node.id, 2), hashUnit(node.id, 3)) * 8
            positions.append(center + jitter)
            nodeCommunityIndices.append(centerIndex)
        }
        let farFieldGroupCount = min(max(communities.count, 1), 24)
        var farFieldGroupByCommunity: [Int: Int] = [:]
        for (index, community) in communities.keys.sorted().enumerated() {
            farFieldGroupByCommunity[community] = index % farFieldGroupCount
        }
        let farFieldGroups = nodeList.map { farFieldGroupByCommunity[$0.community] ?? 0 }

        let repulsion: Float = 18
        let attraction: Float = 0.045
        let damping: Float = 0.86
        var velocities = Array(repeating: SIMD3<Float>.zero, count: nodeList.count)
        let effectiveIterations: Int = {
            if nodeList.count > 600 { return min(iterations, 32) }
            if nodeList.count > 300 { return min(iterations, 40) }
            return iterations
        }()

        for _ in 0..<effectiveIterations {
            var forces = Array(repeating: SIMD3<Float>.zero, count: nodeList.count)
            if nodeList.count <= 220 {
                applyExactRepulsion(
                    nodes: nodeList,
                    positions: positions,
                    repulsion: repulsion,
                    forces: &forces
                )
            } else {
                applyGridRepulsion(
                    nodes: nodeList,
                    positions: positions,
                    farFieldGroups: farFieldGroups,
                    farFieldGroupCount: farFieldGroupCount,
                    repulsion: repulsion,
                    forces: &forces
                )
            }

            for (source, target) in edgePairs {
                var delta = positions[target] - positions[source]
                let dist = simd_length(delta)
                if dist < 0.0001 { continue }
                delta /= dist
                let spring = (dist - 7) * attraction
                let force = delta * spring
                forces[source] += force
                forces[target] -= force
            }

            for index in nodeList.indices {
                let center = communityCenters[nodeCommunityIndices[index]]
                forces[index] += (center - positions[index]) * 0.012
                var velocity = (velocities[index] + forces[index]) * damping
                let speed = simd_length(velocity)
                if speed > 3.2 {
                    velocity *= 3.2 / speed
                }
                velocities[index] = velocity
                positions[index] += velocity
            }
        }

        let maxDegree = max(nodeList.map(\.degree).max() ?? 1, 1)
        let layoutNodes = nodeList.enumerated().map { index, node in
            let radius = 0.35 + (Float(node.degree) / Float(maxDegree)) * 1.4
            return LayoutNode(
                id: node.id,
                position: positions[index],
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

    private static func applyExactRepulsion(
        nodes: [GraphNode],
        positions: [SIMD3<Float>],
        repulsion: Float,
        forces: inout [SIMD3<Float>]
    ) {
        guard nodes.count > 1 else { return }
        for i in 0..<(nodes.count - 1) {
            for j in (i + 1)..<nodes.count {
                applyPairRepulsion(
                    i,
                    j,
                    nodes: nodes,
                    positions: positions,
                    repulsion: repulsion,
                    forces: &forces
                )
            }
        }
    }

    /// Retains exact forces for nearby nodes and collapses the far field into a
    /// small set of community centroids. This removes the O(n²), dictionary-heavy
    /// hot path that stalled larger repositories on iPhone.
    private static func applyGridRepulsion(
        nodes: [GraphNode],
        positions: [SIMD3<Float>],
        farFieldGroups: [Int],
        farFieldGroupCount: Int,
        repulsion: Float,
        forces: inout [SIMD3<Float>]
    ) {
        let cellSize: Float = 6
        var buckets: [GridKey: [Int]] = [:]
        buckets.reserveCapacity(nodes.count / 3)

        for index in nodes.indices {
            let position = positions[index]
            let key = GridKey(
                x: Int(floor(position.x / cellSize)),
                y: Int(floor(position.y / cellSize)),
                z: Int(floor(position.z / cellSize))
            )
            buckets[key, default: []].append(index)
        }

        for key in buckets.keys.sorted() {
            let indices = buckets[key] ?? []
            guard indices.count > 1 else { continue }
            for left in 0..<(indices.count - 1) {
                for right in (left + 1)..<indices.count {
                    applyPairRepulsion(
                        indices[left],
                        indices[right],
                        nodes: nodes,
                        positions: positions,
                        repulsion: repulsion,
                        forces: &forces
                    )
                }
            }
        }

        var groupSums = Array(repeating: SIMD3<Float>.zero, count: farFieldGroupCount)
        var groupCounts = Array(repeating: 0, count: farFieldGroupCount)
        for index in nodes.indices {
            let group = farFieldGroups[index]
            groupSums[group] += positions[index]
            groupCounts[group] += 1
        }

        for index in nodes.indices {
            let ownGroup = farFieldGroups[index]
            for group in 0..<farFieldGroupCount {
                var count = groupCounts[group]
                var sum = groupSums[group]
                if group == ownGroup {
                    count -= 1
                    sum -= positions[index]
                }
                guard count > 0 else { continue }
                let center = sum / Float(count)
                var delta = positions[index] - center
                let distance = max(simd_length(delta), 3.5)
                delta /= distance
                let cohesion: Float = group == ownGroup ? 0.55 : 1
                forces[index] += delta * (repulsion * Float(count) * cohesion / (distance * distance))
            }
        }
    }

    private static func applyPairRepulsion(
        _ first: Int,
        _ second: Int,
        nodes: [GraphNode],
        positions: [SIMD3<Float>],
        repulsion: Float,
        forces: inout [SIMD3<Float>]
    ) {
        var delta = positions[first] - positions[second]
        let distance = max(simd_length(delta), 0.35)
        delta /= distance
        var strength = repulsion / (distance * distance)
        if nodes[first].community == nodes[second].community {
            strength *= 0.55
        }
        let force = delta * strength
        forces[first] += force
        forces[second] -= force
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
