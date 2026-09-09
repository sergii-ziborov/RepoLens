import Foundation
import SceneKit
import UIKit

@MainActor
final class GraphSceneController: NSObject, ObservableObject {
    let scene = SCNScene()
    let cameraNode = SCNNode()
    private let root = SCNNode()
    private let lights = SCNNode()
    private var nodeLookup: [String: SCNNode] = [:]
    private var autoRotate: SCNAction?
    private var currentSnapshot: LayoutSnapshot?
    @Published var selectedID: String?
    var onSelect: ((String?) -> Void)?

    override init() {
        super.init()
        scene.background.contents = UIColor(LensTheme.void)
        scene.rootNode.addChildNode(root)
        scene.rootNode.addChildNode(lights)
        scene.fogStartDistance = 60
        scene.fogEndDistance = 140
        scene.fogColor = UIColor(LensTheme.void)
        scene.fogDensityExponent = 1.4

        cameraNode.name = "camera"
        cameraNode.camera = SCNCamera()
        cameraNode.camera?.zFar = 400
        cameraNode.camera?.zNear = 0.2
        cameraNode.camera?.wantsHDR = true
        cameraNode.camera?.bloomIntensity = 0.85
        cameraNode.camera?.bloomThreshold = 0.35
        cameraNode.camera?.bloomBlurRadius = 8
        cameraNode.camera?.motionBlurIntensity = 0.15
        cameraNode.position = SCNVector3(0, 8, 62)
        cameraNode.look(at: SCNVector3Zero)
        scene.rootNode.addChildNode(cameraNode)

        addLight(color: UIColor(LensTheme.cyan), position: SCNVector3(24, 18, 20), intensity: 450)
        addLight(color: UIColor(LensTheme.magenta), position: SCNVector3(-22, 10, -16), intensity: 380)
        addLight(color: UIColor(LensTheme.gold), position: SCNVector3(0, -20, 12), intensity: 220)
        let ambient = SCNNode()
        ambient.light = SCNLight()
        ambient.light?.type = .ambient
        ambient.light?.color = UIColor(white: 0.22, alpha: 1)
        lights.addChildNode(ambient)

        startIdleRotation()
    }

    func apply(_ snapshot: LayoutSnapshot, selectedID: String?) {
        currentSnapshot = snapshot
        root.childNodes.forEach { $0.removeFromParentNode() }
        nodeLookup.removeAll()

        let positions = Dictionary(uniqueKeysWithValues: snapshot.nodes.map { ($0.id, $0.position) })
        addEdges(snapshot.edges, positions: positions, selectedID: selectedID)
        addNodes(snapshot.nodes, selectedID: selectedID)
        self.selectedID = selectedID
        frameCamera(to: snapshot.nodes)
    }

    func select(_ id: String?) {
        selectedID = id
        guard let snapshot = currentSnapshot else { return }
        apply(snapshot, selectedID: id)
        onSelect?(id)
    }

    func handleTap(at point: CGPoint, in view: SCNView) {
        let hits = view.hitTest(point, options: [
            .searchMode: SCNHitTestSearchMode.closest.rawValue,
            .boundingBoxOnly: false
        ])
        let id = hits.first(where: { $0.node.name != nil && nodeLookup[$0.node.name ?? ""] != nil })?.node.name
            ?? hits.first?.node.parent?.name
        select(id)
        stopIdleRotation()
    }

    func stopIdleRotation() {
        root.removeAction(forKey: "idle-rotate")
    }

    func startIdleRotation() {
        root.removeAction(forKey: "idle-rotate")
        let action = SCNAction.repeatForever(SCNAction.rotateBy(x: 0, y: CGFloat.pi / 7, z: 0, duration: 14))
        root.runAction(action, forKey: "idle-rotate")
    }

    private func addNodes(_ nodes: [LayoutNode], selectedID: String?) {
        let sphere = SCNSphere(radius: 1)
        sphere.segmentCount = 16
        let haloSphere = SCNSphere(radius: 1)
        haloSphere.segmentCount = 12

        let neighborhood: Set<String> = {
            guard let selectedID, let snapshot = currentSnapshot else { return [] }
            var set: Set<String> = [selectedID]
            for edge in snapshot.edges where edge.source == selectedID || edge.target == selectedID {
                set.insert(edge.source)
                set.insert(edge.target)
            }
            return set
        }()

        for node in nodes {
            let color = UIColor(red: CGFloat(node.colorModeValue.x), green: CGFloat(node.colorModeValue.y), blue: CGFloat(node.colorModeValue.z), alpha: 1)
            let material = SCNMaterial()
            material.diffuse.contents = color
            material.emission.contents = color
            material.lightingModel = .constant
            let geometry = sphere.copy() as! SCNGeometry
            geometry.materials = [material]

            let body = SCNNode(geometry: geometry)
            body.scale = SCNVector3(node.radius, node.radius, node.radius)
            body.position = SCNVector3(node.position.x, node.position.y, node.position.z)
            body.name = node.id

            let haloMaterial = SCNMaterial()
            haloMaterial.diffuse.contents = color.withAlphaComponent(0.18)
            haloMaterial.emission.contents = color.withAlphaComponent(0.35)
            haloMaterial.transparent.contents = UIColor.white.withAlphaComponent(0.18)
            haloMaterial.lightingModel = .constant
            haloMaterial.writesToDepthBuffer = false
            let haloGeom = haloSphere.copy() as! SCNGeometry
            haloGeom.materials = [haloMaterial]
            let halo = SCNNode(geometry: haloGeom)
            halo.scale = SCNVector3(2.4, 2.4, 2.4)
            halo.name = node.id
            body.addChildNode(halo)

            if let selectedID {
                let focused = neighborhood.contains(node.id)
                body.opacity = focused ? 1 : 0.12
                if node.id == selectedID {
                    body.runAction(SCNAction.repeatForever(
                        SCNAction.sequence([
                            SCNAction.scale(to: CGFloat(node.radius * 1.25), duration: 0.9),
                            SCNAction.scale(to: CGFloat(node.radius), duration: 0.9)
                        ])
                    ))
                }
            } else if node.degree >= max(nodes.map(\.degree).max() ?? 1, 1) / 3 {
                halo.runAction(SCNAction.repeatForever(
                    SCNAction.sequence([
                        SCNAction.fadeOpacity(to: 0.35, duration: 1.4),
                        SCNAction.fadeOpacity(to: 0.12, duration: 1.4)
                    ])
                ))
            }

            root.addChildNode(body)
            nodeLookup[node.id] = body
        }
    }

    private func addEdges(_ edges: [LayoutEdge], positions: [String: SIMD3<Float>], selectedID: String?) {
        var vertices: [SCNVector3] = []
        var colors: [SIMD4<Float>] = []
        for edge in edges {
            guard let a = positions[edge.source], let b = positions[edge.target] else { continue }
            vertices.append(SCNVector3(a.x, a.y, a.z))
            vertices.append(SCNVector3(b.x, b.y, b.z))
            let focused = selectedID == nil || edge.source == selectedID || edge.target == selectedID
            let alpha: Float = focused ? 0.55 : 0.08
            let tint: SIMD4<Float> = edge.relation == .imports
                ? SIMD4(0.30, 0.91, 1.0, alpha)
                : SIMD4(1.0, 0.30, 0.65, alpha * 0.85)
            colors.append(tint)
            colors.append(tint)
        }
        guard !vertices.isEmpty else { return }
        let sources = [
            SCNGeometrySource(vertices: vertices),
            SCNGeometrySource(data: colors.withUnsafeBufferPointer { Data(buffer: $0) },
                              semantic: .color,
                              vectorCount: colors.count,
                              usesFloatComponents: true,
                              componentsPerVector: 4,
                              bytesPerComponent: MemoryLayout<Float>.size,
                              dataOffset: 0,
                              dataStride: MemoryLayout<SIMD4<Float>>.stride)
        ]
        let indices = (0..<UInt32(vertices.count)).map { $0 }
        let element = SCNGeometryElement(indices: indices, primitiveType: .line)
        let geometry = SCNGeometry(sources: sources, elements: [element])
        let material = SCNMaterial()
        material.lightingModel = .constant
        material.writesToDepthBuffer = false
        geometry.materials = [material]
        root.addChildNode(SCNNode(geometry: geometry))
    }

    private func frameCamera(to nodes: [LayoutNode]) {
        guard !nodes.isEmpty else { return }
        let center = nodes.map(\.position).reduce(SIMD3<Float>.zero, +) / Float(nodes.count)
        let span = nodes.map { simd_length($0.position - center) }.max() ?? 20
        cameraNode.position = SCNVector3(center.x, center.y + span * 0.18, center.z + max(span * 2.1, 28))
        cameraNode.look(at: SCNVector3(center.x, center.y, center.z))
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
}
