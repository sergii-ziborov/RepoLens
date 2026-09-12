import Foundation
import SceneKit
import UIKit
import simd

@MainActor
final class GraphSceneController: NSObject, ObservableObject {
    enum SceneKind {
        case graph
        case towers
    }

    private struct ColorKey: Hashable {
        var red: Int
        var green: Int
        var blue: Int

        init(_ color: SIMD3<Float>) {
            red = Int((color.x * 255).rounded())
            green = Int((color.y * 255).rounded())
            blue = Int((color.z * 255).rounded())
        }
    }

    private enum RoadStyle: Hashable {
        case local
        case imports
        case calls
        case api
        case other
    }

    let scene = SCNScene()
    let cameraNode = SCNNode()
    private let root = SCNNode()
    private var nodeLookup: [String: SCNNode] = [:]
    private var materialCache: [ColorKey: SCNMaterial] = [:]
    private var currentGraph: LayoutSnapshot?
    private var currentTowers: TowerSnapshot?
    private var kind: SceneKind = .graph
    @Published var selectedID: String?
    @Published private(set) var rendersContinuously = false
    @Published private(set) var sceneRevision = 0
    var onSelect: ((String?) -> Void)?

    override init() {
        super.init()
        scene.background.contents = UIColor(LensTheme.void)
        scene.rootNode.addChildNode(root)
        scene.fogStartDistance = 600
        scene.fogEndDistance = 1_600
        scene.fogColor = UIColor(LensTheme.void)

        cameraNode.name = "camera"
        cameraNode.camera = SCNCamera()
        cameraNode.camera?.zFar = 1_600
        cameraNode.camera?.zNear = 0.2
        cameraNode.camera?.wantsHDR = false
        cameraNode.camera?.fieldOfView = 56
        cameraNode.camera?.projectionDirection = .horizontal
        cameraNode.position = SCNVector3(0, 18, 72)
        cameraNode.look(at: SCNVector3Zero)
        scene.rootNode.addChildNode(cameraNode)

        // Geometry uses constant/emissive colors so it stays legible on every GPU
        // without an expensive HDR lighting environment.
    }

    func applyGraph(_ snapshot: LayoutSnapshot, selectedID: String?) {
        kind = .graph
        currentGraph = snapshot
        currentTowers = nil
        rebuild()
        addGraphNodes(snapshot.nodes)
        addGraphEdges(snapshot.edges, positions: Dictionary(uniqueKeysWithValues: snapshot.nodes.map { ($0.id, $0.position) }))
        self.selectedID = selectedID
        applyHighlight(selectedID)
        frameGraph(snapshot.nodes)
        startIdleRotation()
        sceneRevision &+= 1
    }

    func applyTowers(_ snapshot: TowerSnapshot, selectedID: String?) {
        kind = .towers
        currentTowers = snapshot
        currentGraph = nil
        stopIdleRotation()
        rebuild()
        addFloor(snapshot.plates)
        addPlates(snapshot.plates)
        addRoads(snapshot.roads, towers: snapshot.towers)
        addTowers(snapshot.towers)
        addTowerMarkers(snapshot.towers)
        addRoleLabels(snapshot.towers)
        self.selectedID = selectedID
        applyHighlight(selectedID)
        frameTowers(snapshot)
        rendersContinuously = false
        sceneRevision &+= 1
    }

    func handleTap(at point: CGPoint, in view: SCNView) {
        stopIdleRotation()
        if let id = pick(at: point, in: view) {
            selectWithoutRebuild(id)
        }
    }

    func handleDoubleTap(at point: CGPoint, in view: SCNView) {
        stopIdleRotation()
        guard let id = pick(at: point, in: view) else { return }
        selectWithoutRebuild(id)
        elevate(id)
    }

    func selectWithoutRebuild(_ id: String?) {
        selectedID = id
        applyHighlight(id)
        sceneRevision &+= 1
        onSelect?(id)
    }

    private func pick(at point: CGPoint, in view: SCNView) -> String? {
        let hits = view.hitTest(point, options: [
            .searchMode: SCNHitTestSearchMode.closest.rawValue,
            .ignoreHiddenNodes: true,
            .backFaceCulling: false
        ])
        for hit in hits {
            var node: SCNNode? = hit.node
            while let current = node {
                if let name = current.name, nodeLookup[name] != nil {
                    return name
                }
                node = current.parent
            }
        }
        return nil
    }

    private func applyHighlight(_ id: String?) {
        let neighborhood: Set<String> = {
            guard let id else { return [] }
            var set: Set<String> = [id]
            if let graph = currentGraph {
                for edge in graph.edges where edge.source == id || edge.target == id {
                    set.insert(edge.source)
                    set.insert(edge.target)
                }
            }
            if let towers = currentTowers,
               let tower = tower(containing: id, in: towers) {
                set.insert(tower.id)
                for segment in tower.segments { set.insert(segment.id) }
                for other in towers.towers where other.module == tower.module {
                    set.insert(other.id)
                }
                for road in towers.roads where road.source == tower.id || road.target == tower.id {
                    set.insert(road.source)
                    set.insert(road.target)
                }
            }
            return set
        }()

        var focusByNode: [ObjectIdentifier: (node: SCNNode, focused: Bool)] = [:]
        for (nodeID, node) in nodeLookup {
            let key = ObjectIdentifier(node)
            let focused = id == nil || neighborhood.contains(nodeID)
            if let existing = focusByNode[key] {
                focusByNode[key] = (node, existing.focused || focused)
            } else {
                focusByNode[key] = (node, focused)
            }
        }
        for value in focusByNode.values {
            value.node.opacity = value.focused ? 1 : 0.14
        }
    }

    private func elevate(_ id: String) {
        guard let node = nodeLookup[id] else { return }
        let position = node.worldPosition
        let height: Float
        if let snapshot = currentTowers, let tower = tower(containing: id, in: snapshot) {
            height = tower.segments.reduce(Float(0)) { $0 + $1.height + TowerLayout.segmentGap }
        } else {
            height = 12
        }
        cameraNode.position = SCNVector3(position.x + 22, max(height * 0.55, 10), position.z + 28)
        cameraNode.look(at: SCNVector3(position.x, height * 0.45, position.z))
        sceneRevision &+= 1
    }

    private func tower(containing id: String, in snapshot: TowerSnapshot) -> Tower? {
        snapshot.towers.first { tower in
            tower.id == id || tower.segments.contains(where: { $0.id == id })
        }
    }

    private func rebuild() {
        root.childNodes.forEach { $0.removeFromParentNode() }
        nodeLookup.removeAll(keepingCapacity: true)
    }

    private func addGraphNodes(_ nodes: [LayoutNode]) {
        let sphere = SCNSphere(radius: 1)
        sphere.segmentCount = 12
        for node in nodes {
            let material = material(for: node.colorModeValue)
            let geometry = sphere.copy() as! SCNGeometry
            geometry.materials = [material]
            let body = SCNNode(geometry: geometry)
            let visual = max(0.55, node.radius)
            body.scale = SCNVector3(visual, visual, visual)
            body.position = SCNVector3(node.position.x, node.position.y, node.position.z)
            body.name = node.id
            root.addChildNode(body)
            nodeLookup[node.id] = body
        }
    }

    private func addGraphEdges(_ edges: [LayoutEdge], positions: [String: SIMD3<Float>]) {
        var vertices: [SCNVector3] = []
        vertices.reserveCapacity(edges.count * 2)
        for edge in edges {
            guard let a = positions[edge.source], let b = positions[edge.target] else { continue }
            vertices.append(SCNVector3(a.x, a.y, a.z))
            vertices.append(SCNVector3(b.x, b.y, b.z))
        }
        addLineGeometry(vertices, color: UIColor(LensTheme.cyan), opacity: 0.62)
    }

    private func addFloor(_ plates: [TowerPlate]) {
        guard !plates.isEmpty else { return }
        let minX = plates.map { $0.cx - $0.half }.min()! - 16
        let maxX = plates.map { $0.cx + $0.half }.max()! + 16
        let minZ = plates.map { $0.cz - $0.half }.min()! - 16
        let maxZ = plates.map { $0.cz + $0.half }.max()! + 16
        var vertices: [SCNVector3] = []
        var x = floor(minX / TowerLayout.fileSpacing) * TowerLayout.fileSpacing
        while x <= maxX {
            vertices.append(SCNVector3(x, -0.04, minZ))
            vertices.append(SCNVector3(x, -0.04, maxZ))
            x += TowerLayout.fileSpacing
        }
        var z = floor(minZ / TowerLayout.fileSpacing) * TowerLayout.fileSpacing
        while z <= maxZ {
            vertices.append(SCNVector3(minX, -0.04, z))
            vertices.append(SCNVector3(maxX, -0.04, z))
            z += TowerLayout.fileSpacing
        }
        addLineGeometry(vertices, color: UIColor(LensTheme.cyan), opacity: 0.16)
    }

    private func addPlates(_ plates: [TowerPlate]) {
        var decorations: [SCNVector3] = []
        for plate in plates {
            let plane = SCNPlane(width: CGFloat(plate.half * 2), height: CGFloat(plate.half * 2))
            let material = SCNMaterial()
            material.diffuse.contents = UIColor(LensTheme.elevated)
            material.emission.contents = UIColor(LensTheme.elevated)
            material.lightingModel = .constant
            material.isDoubleSided = true
            material.transparency = 0.92
            plane.materials = [material]
            let node = SCNNode(geometry: plane)
            node.eulerAngles = SCNVector3(-Float.pi / 2, 0, 0)
            node.position = SCNVector3(plate.cx, 0.02, plate.cz)
            root.addChildNode(node)

            appendPlateDecorations(plate, to: &decorations)

            let text = SCNText(string: plate.name.uppercased(), extrusionDepth: 0.08)
            text.font = UIFont.monospacedSystemFont(ofSize: 2.0, weight: .semibold)
            text.flatness = 0.3
            text.firstMaterial?.diffuse.contents = UIColor(LensTheme.cyan)
            text.firstMaterial?.emission.contents = UIColor(LensTheme.cyan)
            text.firstMaterial?.lightingModel = .constant
            let label = SCNNode(geometry: text)
            let (minimum, maximum) = text.boundingBox
            label.scale = SCNVector3(0.34, 0.34, 0.34)
            label.position = SCNVector3(
                plate.cx - Float(maximum.x - minimum.x) * 0.17,
                0.32,
                plate.cz - plate.half - 3.2
            )
            root.addChildNode(label)
        }
        addLineGeometry(decorations, color: UIColor(LensTheme.cyan), opacity: 0.68)
    }

    private func appendPlateDecorations(_ plate: TowerPlate, to vertices: inout [SCNVector3]) {
        let left = plate.cx - plate.half
        let right = plate.cx + plate.half
        let near = plate.cz - plate.half
        let far = plate.cz + plate.half
        let y: Float = 0.07
        appendLine(from: SCNVector3(left, y, near), to: SCNVector3(right, y, near), into: &vertices)
        appendLine(from: SCNVector3(right, y, near), to: SCNVector3(right, y, far), into: &vertices)
        appendLine(from: SCNVector3(right, y, far), to: SCNVector3(left, y, far), into: &vertices)
        appendLine(from: SCNVector3(left, y, far), to: SCNVector3(left, y, near), into: &vertices)

        let bracket: Float = 3.2
        for (x, z, sx, sz) in [
            (left, near, Float(1), Float(1)), (right, near, -Float(1), Float(1)),
            (left, far, Float(1), -Float(1)), (right, far, -Float(1), -Float(1))
        ] {
            appendLine(from: SCNVector3(x, y + 0.01, z), to: SCNVector3(x + sx * bracket, y + 0.01, z), into: &vertices)
            appendLine(from: SCNVector3(x, y + 0.01, z), to: SCNVector3(x, y + 0.01, z + sz * bracket), into: &vertices)
        }
    }

    private func addRoads(_ roads: [TowerRoad], towers: [Tower]) {
        let byID = Dictionary(uniqueKeysWithValues: towers.map { ($0.id, $0) })
        var grouped: [RoadStyle: [SCNVector3]] = [:]
        for road in roads {
            guard let source = byID[road.source], let target = byID[road.target] else { continue }
            let style = roadStyle(for: road, source: source, target: target)
            let y: Float = 0.18
            let a = SCNVector3(source.x, y, source.z)
            let b = SCNVector3(target.x, y, target.z)
            if abs(source.x - target.x) >= abs(source.z - target.z) {
                let midX = (source.x + target.x) / 2
                let c = SCNVector3(midX, y, source.z)
                let d = SCNVector3(midX, y, target.z)
                appendLine(from: a, to: c, into: &grouped[style, default: []])
                appendLine(from: c, to: d, into: &grouped[style, default: []])
                appendLine(from: d, to: b, into: &grouped[style, default: []])
            } else {
                let midZ = (source.z + target.z) / 2
                let c = SCNVector3(source.x, y, midZ)
                let d = SCNVector3(target.x, y, midZ)
                appendLine(from: a, to: c, into: &grouped[style, default: []])
                appendLine(from: c, to: d, into: &grouped[style, default: []])
                appendLine(from: d, to: b, into: &grouped[style, default: []])
            }
        }

        for (style, vertices) in grouped {
            let appearance: (UIColor, CGFloat) = switch style {
            case .local: (UIColor(LensTheme.muted), 0.42)
            case .imports: (UIColor(LensTheme.cyan), 0.78)
            case .calls: (UIColor(LensTheme.magenta), 0.76)
            case .api: (UIColor(LensTheme.coral), 0.88)
            case .other: (UIColor(LensTheme.gold), 0.62)
            }
            addLineGeometry(vertices, color: appearance.0, opacity: appearance.1)
        }
    }

    private func roadStyle(for road: TowerRoad, source: Tower, target: Tower) -> RoadStyle {
        if source.module == target.module { return .local }
        switch road.relation {
        case .imports, .reExports: return .imports
        case .calls: return .calls
        case .exposes, .consumes: return .api
        default: return .other
        }
    }

    private func addTowers(_ towers: [Tower]) {
        for tower in towers {
            guard let geometry = towerGeometry(tower) else { continue }
            let node = SCNNode(geometry: geometry)
            node.name = tower.id
            node.position = SCNVector3(tower.x, 0, tower.z)
            root.addChildNode(node)
            nodeLookup[tower.id] = node
            for segment in tower.segments {
                nodeLookup[segment.id] = node
            }
        }
    }

    private func towerGeometry(_ tower: Tower) -> SCNGeometry? {
        var vertices: [SCNVector3] = []
        var normals: [SCNVector3] = []
        var indicesByColor: [ColorKey: [UInt32]] = [:]
        var colors: [ColorKey: SIMD3<Float>] = [:]
        var y: Float = 0

        for segment in tower.segments {
            let key = ColorKey(segment.color)
            colors[key] = segment.color
            appendBox(
                width: tower.width,
                minY: y,
                maxY: y + segment.height,
                vertices: &vertices,
                normals: &normals,
                indices: &indicesByColor[key, default: []]
            )
            y += segment.height + TowerLayout.segmentGap
        }
        guard !vertices.isEmpty else { return nil }

        let orderedKeys = indicesByColor.keys.sorted {
            ($0.red, $0.green, $0.blue) < ($1.red, $1.green, $1.blue)
        }
        let elements = orderedKeys.map { key in
            SCNGeometryElement(indices: indicesByColor[key] ?? [], primitiveType: .triangles)
        }
        let geometry = SCNGeometry(
            sources: [SCNGeometrySource(vertices: vertices), SCNGeometrySource(normals: normals)],
            elements: elements
        )
        geometry.materials = orderedKeys.compactMap { key in colors[key].map(material(for:)) }
        return geometry
    }

    private func appendBox(
        width: Float,
        minY: Float,
        maxY: Float,
        vertices: inout [SCNVector3],
        normals: inout [SCNVector3],
        indices: inout [UInt32]
    ) {
        let half = width / 2
        let faces: [(SCNVector3, [SCNVector3])] = [
            (SCNVector3(0, 0, 1), [SCNVector3(-half, minY, half), SCNVector3(half, minY, half), SCNVector3(half, maxY, half), SCNVector3(-half, maxY, half)]),
            (SCNVector3(0, 0, -1), [SCNVector3(half, minY, -half), SCNVector3(-half, minY, -half), SCNVector3(-half, maxY, -half), SCNVector3(half, maxY, -half)]),
            (SCNVector3(1, 0, 0), [SCNVector3(half, minY, half), SCNVector3(half, minY, -half), SCNVector3(half, maxY, -half), SCNVector3(half, maxY, half)]),
            (SCNVector3(-1, 0, 0), [SCNVector3(-half, minY, -half), SCNVector3(-half, minY, half), SCNVector3(-half, maxY, half), SCNVector3(-half, maxY, -half)]),
            (SCNVector3(0, 1, 0), [SCNVector3(-half, maxY, half), SCNVector3(half, maxY, half), SCNVector3(half, maxY, -half), SCNVector3(-half, maxY, -half)]),
            (SCNVector3(0, -1, 0), [SCNVector3(-half, minY, -half), SCNVector3(half, minY, -half), SCNVector3(half, minY, half), SCNVector3(-half, minY, half)])
        ]

        for (normal, face) in faces {
            let base = UInt32(vertices.count)
            vertices.append(contentsOf: face)
            normals.append(contentsOf: Array(repeating: normal, count: 4))
            indices.append(contentsOf: [base, base + 1, base + 2, base, base + 2, base + 3])
        }
    }

    private func addTowerMarkers(_ towers: [Tower]) {
        var normal: [SCNVector3] = []
        var entry: [SCNVector3] = []
        var dead: [SCNVector3] = []
        var docs: [SCNVector3] = []
        for tower in towers {
            if tower.isDead {
                appendRing(for: tower, to: &dead)
            } else if tower.isEntry {
                appendRing(for: tower, to: &entry)
            } else if tower.isDocument {
                appendRing(for: tower, to: &docs)
            } else {
                appendRing(for: tower, to: &normal)
            }
        }
        addLineGeometry(normal, color: UIColor(LensTheme.cyan), opacity: 0.58)
        addLineGeometry(entry, color: UIColor(LensTheme.mint), opacity: 0.96)
        addLineGeometry(dead, color: UIColor(LensTheme.coral), opacity: 0.92)
        addLineGeometry(docs, color: UIColor(LensTheme.muted), opacity: 0.54)
    }

    private func appendRing(for tower: Tower, to vertices: inout [SCNVector3]) {
        let radius = tower.width * 0.74
        let steps = 16
        for index in 0..<steps {
            let a = Float(index) / Float(steps) * Float.pi * 2
            let b = Float(index + 1) / Float(steps) * Float.pi * 2
            vertices.append(SCNVector3(tower.x + cos(a) * radius, 0.12, tower.z + sin(a) * radius))
            vertices.append(SCNVector3(tower.x + cos(b) * radius, 0.12, tower.z + sin(b) * radius))
        }
    }

    private func addRoleLabels(_ towers: [Tower]) {
        for tower in towers.filter({ $0.isEntry || $0.isDead }).prefix(24) {
            let value = tower.isDead ? "DEAD" : "ENTRY"
            let color = tower.isDead ? UIColor(LensTheme.coral) : UIColor(LensTheme.mint)
            let text = SCNText(string: value, extrusionDepth: 0)
            text.font = UIFont.monospacedSystemFont(ofSize: 1.25, weight: .bold)
            text.flatness = 0.7
            text.firstMaterial?.diffuse.contents = color
            text.firstMaterial?.emission.contents = color
            text.firstMaterial?.lightingModel = .constant
            let label = SCNNode(geometry: text)
            label.scale = SCNVector3(0.28, 0.28, 0.28)
            let height = tower.segments.reduce(Float(0)) { $0 + $1.height + TowerLayout.segmentGap }
            label.position = SCNVector3(tower.x - tower.width, height + 0.8, tower.z)
            label.constraints = [SCNBillboardConstraint()]
            root.addChildNode(label)
        }
    }

    private func frameGraph(_ nodes: [LayoutNode]) {
        guard !nodes.isEmpty else { return }
        let center = nodes.map(\.position).reduce(SIMD3<Float>.zero, +) / Float(nodes.count)
        let span = nodes.map { simd_length($0.position - center) }.max() ?? 20
        cameraNode.position = SCNVector3(center.x, center.y + span * 0.18, center.z + max(span * 2.1, 28))
        cameraNode.look(at: SCNVector3(center.x, center.y, center.z))
        configureDepth(for: span)
    }

    private func frameTowers(_ snapshot: TowerSnapshot) {
        let xs = snapshot.towers.map(\.x)
        let zs = snapshot.towers.map(\.z)
        let cx = ((xs.min() ?? 0) + (xs.max() ?? 0)) / 2
        let cz = ((zs.min() ?? 0) + (zs.max() ?? 0)) / 2
        let span = max((xs.max() ?? 20) - (xs.min() ?? -20), (zs.max() ?? 20) - (zs.min() ?? -20))
        let maxHeight = snapshot.towers.map { tower in
            tower.segments.reduce(Float(0)) { $0 + $1.height + TowerLayout.segmentGap }
        }.max() ?? 10
        cameraNode.position = SCNVector3(cx + span * 0.46, max(42, maxHeight * 0.80, span * 0.70), cz + span)
        cameraNode.look(at: SCNVector3(cx, min(maxHeight * 0.18, 18), cz))
        configureDepth(for: max(span, maxHeight))
    }

    func startIdleRotation() {
        guard kind == .graph else { return }
        root.removeAction(forKey: "idle-rotate")
        root.runAction(
            SCNAction.repeatForever(SCNAction.rotateBy(x: 0, y: CGFloat.pi / 9, z: 0, duration: 16)),
            forKey: "idle-rotate"
        )
        rendersContinuously = true
    }

    func stopIdleRotation() {
        root.removeAction(forKey: "idle-rotate")
        rendersContinuously = false
    }

    private func appendLine(from: SCNVector3, to: SCNVector3, into vertices: inout [SCNVector3]) {
        vertices.append(from)
        vertices.append(to)
    }

    private func addLineGeometry(_ vertices: [SCNVector3], color: UIColor, opacity: CGFloat) {
        guard !vertices.isEmpty else { return }
        let source = SCNGeometrySource(vertices: vertices)
        let indices = (0..<UInt32(vertices.count)).map { $0 }
        let element = SCNGeometryElement(indices: indices, primitiveType: .line)
        let geometry = SCNGeometry(sources: [source], elements: [element])
        let material = SCNMaterial()
        let opaqueColor = color.withAlphaComponent(1)
        material.diffuse.contents = opaqueColor
        material.emission.contents = opaqueColor
        material.lightingModel = .constant
        material.transparency = opacity
        material.blendMode = .add
        material.readsFromDepthBuffer = true
        material.writesToDepthBuffer = false
        geometry.materials = [material]
        root.addChildNode(SCNNode(geometry: geometry))
    }

    private func material(for rgb: SIMD3<Float>) -> SCNMaterial {
        let key = ColorKey(rgb)
        if let cached = materialCache[key] { return cached }
        let color = uiColor(rgb)
        let material = SCNMaterial()
        material.diffuse.contents = boosted(color)
        material.emission.contents = boosted(color)
        material.lightingModel = .constant
        material.readsFromDepthBuffer = true
        material.writesToDepthBuffer = true
        materialCache[key] = material
        return material
    }

    private func configureDepth(for span: Float) {
        let safeSpan = max(span, 20)
        scene.fogStartDistance = CGFloat(max(220, safeSpan * 2.6))
        scene.fogEndDistance = CGFloat(max(700, safeSpan * 5.2))
        cameraNode.camera?.zFar = Double(max(1_600, safeSpan * 8))
    }

    private func boosted(_ color: UIColor) -> UIColor {
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        guard color.getRed(&red, green: &green, blue: &blue, alpha: &alpha) else { return color }
        return UIColor(
            red: min(1, red * 1.16 + 0.035),
            green: min(1, green * 1.16 + 0.035),
            blue: min(1, blue * 1.16 + 0.035),
            alpha: alpha
        )
    }

    private func uiColor(_ rgb: SIMD3<Float>) -> UIColor {
        UIColor(red: CGFloat(rgb.x), green: CGFloat(rgb.y), blue: CGFloat(rgb.z), alpha: 1)
    }
}
