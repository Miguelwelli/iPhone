import SwiftUI
import SceneKit

/// SceneKit's native view exposes playback explicitly so edit scenes stay paused.
struct NativeSceneView: UIViewRepresentable {
    let scene: SCNScene?
    let playing: Bool

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.allowsCameraControl = true
        view.autoenablesDefaultLighting = true
        return view
    }

    func updateUIView(_ view: SCNView, context: Context) {
        if view.scene !== scene { view.scene = scene }
        view.isPlaying = playing
    }
}
