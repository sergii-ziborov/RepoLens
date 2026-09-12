import SwiftUI
import SceneKit

struct GraphSceneView: UIViewRepresentable {
    @ObservedObject var controller: GraphSceneController

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.scene = controller.scene
        view.backgroundColor = UIColor(LensTheme.void)
        view.allowsCameraControl = true
        view.antialiasingMode = .multisampling2X
        view.preferredFramesPerSecond = ProcessInfo.processInfo.isLowPowerModeEnabled ? 30 : 60
        view.isPlaying = controller.rendersContinuously
        view.rendersContinuously = controller.rendersContinuously
        view.autoenablesDefaultLighting = false
        view.pointOfView = controller.cameraNode
        view.defaultCameraController.interactionMode = .orbitTurntable
        view.defaultCameraController.inertiaEnabled = true

        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tapped(_:)))
        tap.cancelsTouchesInView = false
        tap.delegate = context.coordinator
        view.addGestureRecognizer(tap)

        let doubleTap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.doubleTapped(_:)))
        doubleTap.numberOfTapsRequired = 2
        doubleTap.cancelsTouchesInView = false
        doubleTap.delegate = context.coordinator
        view.addGestureRecognizer(doubleTap)
        tap.require(toFail: doubleTap)

        context.coordinator.view = view
        context.coordinator.lastSceneRevision = controller.sceneRevision
        if !controller.rendersContinuously {
            context.coordinator.primeStaticFrame(revision: controller.sceneRevision)
        }
        return view
    }

    func updateUIView(_ uiView: SCNView, context: Context) {
        uiView.scene = controller.scene
        uiView.pointOfView = controller.cameraNode
        if controller.rendersContinuously {
            context.coordinator.staticFrameTask?.cancel()
            context.coordinator.staticFrameTask = nil
            uiView.isPlaying = true
            uiView.rendersContinuously = true
        } else if context.coordinator.lastSceneRevision == controller.sceneRevision,
                  context.coordinator.staticFrameTask == nil {
            uiView.rendersContinuously = false
            uiView.isPlaying = false
        }
        if context.coordinator.lastSceneRevision != controller.sceneRevision {
            context.coordinator.lastSceneRevision = controller.sceneRevision
            uiView.setNeedsDisplay()
            if !controller.rendersContinuously {
                context.coordinator.primeStaticFrame(revision: controller.sceneRevision)
            }
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(controller: controller)
    }

    @MainActor
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        let controller: GraphSceneController
        weak var view: SCNView?
        var lastSceneRevision = -1
        var staticFrameTask: Task<Void, Never>?

        init(controller: GraphSceneController) {
            self.controller = controller
        }

        func primeStaticFrame(revision: Int) {
            guard let view else { return }
            staticFrameTask?.cancel()
            view.isPlaying = true
            view.rendersContinuously = true
            staticFrameTask = Task { @MainActor [weak self, weak view] in
                try? await Task.sleep(nanoseconds: 120_000_000)
                guard !Task.isCancelled,
                      let self,
                      let view,
                      revision == self.controller.sceneRevision,
                      !self.controller.rendersContinuously else { return }
                view.rendersContinuously = false
                view.isPlaying = false
                view.setNeedsDisplay()
                self.staticFrameTask = nil
            }
        }

        @objc func tapped(_ gesture: UITapGestureRecognizer) {
            guard let view else { return }
            controller.handleTap(at: gesture.location(in: view), in: view)
        }

        @objc func doubleTapped(_ gesture: UITapGestureRecognizer) {
            guard let view else { return }
            controller.handleDoubleTap(at: gesture.location(in: view), in: view)
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
            true
        }
    }
}
