import SwiftUI
import SceneKit

struct GraphSceneView: UIViewRepresentable {
    @ObservedObject var controller: GraphSceneController

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.scene = controller.scene
        view.backgroundColor = UIColor(LensTheme.void)
        view.allowsCameraControl = true
        view.antialiasingMode = .multisampling4X
        view.preferredFramesPerSecond = 60
        view.isPlaying = true
        view.autoenablesDefaultLighting = false
        view.pointOfView = controller.cameraNode
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tapped(_:)))
        tap.cancelsTouchesInView = false
        view.addGestureRecognizer(tap)
        context.coordinator.view = view
        return view
    }

    func updateUIView(_ uiView: SCNView, context: Context) {
        uiView.scene = controller.scene
        uiView.pointOfView = controller.cameraNode
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(controller: controller)
    }

    @MainActor
    final class Coordinator {
        let controller: GraphSceneController
        weak var view: SCNView?

        init(controller: GraphSceneController) {
            self.controller = controller
        }

        @objc func tapped(_ gesture: UITapGestureRecognizer) {
            guard let view else { return }
            controller.stopIdleRotation()
            controller.handleTap(at: gesture.location(in: view), in: view)
        }
    }
}
