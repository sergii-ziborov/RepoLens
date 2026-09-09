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

    let scene = SCNScene()
    let cameraNode = SCNNode()
    private let root = SCNNode()
    private let lights = SCNNode()
    private var nodeLookup: [String: SCNNode] = [:]
    private var currentGraph: LayoutSnapshot?
    private var currentTowers: TowerSnapshot?
    private var kind: SceneKind = .graph
    @Published var selectedID: String?
    var onSelect: ((String?) -> Void)?

    override init() {
        super.init()
        scene.background.contents = UIColor(LensTheme.void)
        scene.rootNode.addChildNode(root)
        scene.rootNode.addChildNode(lights)
        scene.fogStartDistance = 80
        scene.fogEndDistance = 220
        scene.fogColor = UIColor(LensTheme.void)

        cameraNode.name = "camera"
        cameraNode.camera = SCNCamera()
        cameraNode.camera?.zFar = 800
        cameraNode.camera?.zNear = 0.2
        cameraNode.camera?.wantsHDR = true
        cameraNode.camera?.bloomIntensity = 0.85
        cameraNode.camera?.bloomThreshold = 0.35
        cameraNode.camera?.bloomBlurRadius = 8
        cameraNode.position = SCNVector3(0, 18, 72)
        cameraNode.look(at: SCNVector3Zero)
        scene.rootNode.addChildNode(cameraNode)

        addLight(color: UIColor(LensTheme.cyan), position: SCNVector3(40, 50, 30), intensity: 600)
        addLight(color: UIColor(LensTheme.magenta), position: SCNVector3(-30, 28, -24), intensity: 420)
        addLight(color: UIColor(LensTheme.gold), position: SCNVector3(0, 12, 40), intensity: 260)
        let ambient = SCNNode()
        ambient.light = SCNLight()
        ambient.light?.type = .ambient
        ambient.light?.color = UIColor(white: 0.28, alpha: 1)
        lights.addChildNode(ambient)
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
    }

    func applyTowers(_ snapshot: TowerSnapshot, selectedID: String?) {
        kind = .towers
        currentTowers = snapshot
        currentGraph = nil
        stopIdleRotation()
        rebuild()
        addPlates(snapshot.plates)
        addTowers(snapshot.towers)
        self.selectedID = selectedID
        applyHighlight(selectedID)
        frameTowers(snapshot)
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
        onSelect?(id)
    }

    private func pick(at point: CGPoint, in view: SCNView) -> String? {
        var best: (id: String, distance: CGFloat)?
        for (id, node) in nodeLookup {
            let projected = view.projectPoint(node.worldPosition)
            if projected.z <= 0 || projected.z >= 1 { continue }
            let distance = hypot(CGFloat(projected.x) - point.x, CGFloat(projected.y) - point.y)
            if distance < 52, best == nil || distance < best!.distance {
                best = (id, distance)
            }
        }
        if let best { return best.id }
        let hits = view.hitTest(point, options: [
            .searchMode: SCNHitTestSearchMode.closest.rawValue,
            .boundingBoxOnly: true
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
            if let towers = currentTowers, let tower = towers.towers.first(where: { $0.id == id }) {
                for other in towers.towers where other.module == tower.module {
                    set.insert(other.id)
                }
            }
            return set
        }()
        for (nid, node) in nodeLookup {
            let focused = id == nil || neighborhood.contains(nid)
            node.opacity = focused ? 1 : 0.16
        }
    }

    private func elevate(_ id: String) {
        guard let node = nodeLookup[id] else { return }
        let position = node.worldPosition
        let height: Float
        if let tower = currentTowers?.towers.first(where: { $0.id == id }) {
            height = tower.segments.reduce(Float(0)) { $0 + $1.height + TowerLayout.segmentGap }
        } else {
            height = 12
        }
        cameraNode.position = SCNVector3(position.x + 22, max(height * 0.55, 10), position.z + 28)
        cameraNode.look(at: SCNVector3(position.x, height * 0.45, position.z))
    }

    private func rebuild() {
        root.childNodes.forEach { $0.removeFromParentNode() }
        nodeLookup.removeAll()
    }

    private func addGraphNodes(_ nodes: [LayoutNode]) {
        let sphere = SCNSphere(radius: 1)
        sphere.segmentCount = 16
        for node in nodes {
            let color = uiColor(node.colorModeValue)
            let material = SCNMaterial()
            material.diffuse.contents = color
            material.emission.contents = color
            material.lightingModel = .constant
            let geometry = sphere.copy() as! SCNGeometry
            geometry.materials = [material]
            let body = SCNNode(geometry: geometry)
            let visual = max(0.55, node.radius)
            body.scale = SCNVector3(visual, visual, visual)
            body.position = SCNVector3(node.position.x, node.position.y, node.position.z)
            body.name = node.id
            let hit = SCNSphere(radius: 2.4)
            let hitMaterial = SCNMaterial()
            hitMaterial.diffuse.contents = UIColor.clear
            hitMaterial.transparency = 0.0
            hit.materials = [hitMaterial]
            let hitNode = SCNNode(geometry: hit)
            hitNode.name = node.id
            body.addChildNode(hitNode)
            root.addChildNode(body)
            nodeLookup[node.id] = body
        }
    }

    private func addGraphEdges(_ edges: [LayoutEdge], positions: [String: SIMD3<Float>]) {
        var vertices: [SCNVector3] = []
        for edge in edges {
            guard let a = positions[edge.source], let b = positions[edge.target] else { continue }
            vertices.append(SCNVector3(a.x, a.y, a.z))
            vertices.append(SCNVector3(b.x, b.y, b.z))
        }
        guard !vertices.isEmpty else { return }
        let source = SCNGeometrySource(vertices: vertices)
        let indices = (0..<UInt32(vertices.count)).map { $0 }
        let element = SCNGeometryElement(indices: indices, primitiveType: .line)
        let geometry = SCNGeometry(sources: [source], elements: [element])
        let material = SCNMaterial()
        material.diffuse.contents = UIColor(LensTheme.cyan).withAlphaComponent(0.45)
        material.emission.contents = UIColor(LensTheme.cyan).withAlphaComponent(0.35)
        material.lightingModel = .constant
        geometry.materials = [material]
        root.addChildNode(SCNNode(geometry: geometry))
    }

    private func addPlates(_ plates: [TowerPlate]) {
        for plate in plates {
            let plane = SCNPlane(width: CGFloat(plate.half * 2), height: CGFloat(plate.half * 2))
            let material = SCNMaterial()
            material.diffuse.contents = UIColor(LensTheme.elevated)
            material.emission.contents = UIColor(LensTheme.cyan).withAlphaComponent(0.08)
            material.isDoubleSided = true
            plane.materials = [material]
            let node = SCNNode(geometry: plane)
            node.eulerAngles = SCNVector3(-Float.pi / 2, 0, 0)
            node.position = SCNVector3(plate.cx, 0.02, plate.cz)
            root.addChildNode(node)

            let text = SCNText(string: plate.name, extrusionDepth: 0.2)
            text.font = UIFont.systemFont(ofSize: 2.2, weight: .semibold)
            text.flatness = 0.2
            text.firstMaterial?.diffuse.contents = UIColor(LensTheme.cyan)
            text.firstMaterial?.emission.contents = UIColor(LensTheme.cyan)
            let label = SCNNode(geometry: text)
            let (min, max) = text.boundingBox
            label.scale = SCNVector3(0.35, 0.35, 0.35)
            label.position = SCNVector3(plate.cx - Float(max.x - min.x) * 0.17, 0.4, plate.cz - plate.half + 1.2)
            root.addChildNode(label)
        }
    }

    private func addTowers(_ towers: [Tower]) {
        for tower in towers {
            let group = SCNNode()
            group.name = tower.id
            group.position = SCNVector3(tower.x, 0, tower.z)
            var y: Float = 0
            for segment in tower.segments {
                let box = SCNBox(
                    width: CGFloat(tower.width),
                    height: CGFloat(segment.height),
                    length: CGFloat(tower.width),
                    chamferRadius: 0.08
                )
                let color = uiColor(segment.color)
                let material = SCNMaterial()
                material.diffuse.contents = color
                material.emission.contents = color.withAlphaComponent(0.55)
                material.metalness.contents = 0.25
                material.roughness.contents = 0.4
                box.materials = [material]
                let node = SCNNode(geometry: box)
                node.position = SCNVector3(0, y + segment.height / 2, 0)
                node.name = segment.id
                group.addChildNode(node)
                y += segment.height + TowerLayout.segmentGap
            }
            let ring = SCNTorus(ringRadius: CGFloat(tower.width * 0.7), pipeRadius: 0.08)
            let ringMaterial = SCNMaterial()
            ringMaterial.diffuse.contents = UIColor(LensTheme.cyan).withAlphaComponent(0.45)
            ringMaterial.emission.contents = UIColor(LensTheme.cyan).withAlphaComponent(0.35)
            ring.materials = [ringMaterial]
            let ringNode = SCNNode(geometry: ring)
            ringNode.position = SCNVector3(0, 0.06, 0)
            group.addChildNode(ringNode)
            root.addChildNode(group)
            nodeLookup[tower.id] = group
            for segment in tower.segments {
                nodeLookup[segment.id] = group
            }
        }
    }

    private func frameGraph(_ nodes: [LayoutNode]) {
        guard !nodes.isEmpty else { return }
        let center = nodes.map(\.position).reduce(SIMD3<Float>.zero, +) / Float(nodes.count)
        let span = nodes.map { simd_length($0.position - center) }.max() ?? 20
        cameraNode.position = SCNVector3(center.x, center.y + span * 0.18, center.z + max(span * 2.1, 28))
        cameraNode.look(at: SCNVector3(center.x, center.y, center.z))
    }

    private func frameTowers(_ snapshot: TowerSnapshot) {
        let xs = snapshot.towers.map(\.x)
        let zs = snapshot.towers.map(\.z)
        let cx = ((xs.min() ?? 0) + (xs.max() ?? 0)) / 2
        let cz = ((zs.min() ?? 0) + (zs.max() ?? 0)) / 2
        let span = max((xs.max() ?? 20) - (xs.min() ?? -20), (zs.max() ?? 20) - (zs.min() ?? -20))
        cameraNode.position = SCNVector3(cx + span * 0.35, max(42, span * 0.55), cz + span * 0.7)
        cameraNode.look(at: SCNVector3(cx, 0, cz))
    }

    func startIdleRotation() {
        guard kind == .graph else { return }
        root.removeAction(forKey: "idle-rotate")
        root.runAction(
            SCNAction.repeatForever(SCNAction.rotateBy(x: 0, y: CGFloat.pi / 9, z: 0, duration: 16)),
            forKey: "idle-rotate"
        )
    }

    func stopIdleRotation() {
        root.removeAction(forKey: "idle-rotate")
    }

    private func addLight(color: UIColor, position: SCNVector3, intensity: CGFloat) {
        let node = SCNNode()
        node.light = SCNLight()
        node.light?.type = .omni
        node.light?.color = color
        node.light?.intensity = intensity
        node.position = position
        lights.addChildNode(node)
    }

    private func uiColor(_ rgb: SIMD3<Float>) -> UIColor {
        UIColor(red: CGFloat(rgb.x), green: CGFloat(rgb.y), blue: CGFloat(rgb.z), alpha: 1)
    }
}
