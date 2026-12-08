import MetalKit
import QuartzCore
import SwiftUI

struct SBSRendererView: UIViewRepresentable {
    @ObservedObject var settings: LensSettings

    func makeCoordinator() -> Renderer { Renderer(settings: settings) }

    func makeUIView(context: Context) -> MTKView {
        let view = MTKView(frame: .zero, device: MTLCreateSystemDefaultDevice())
        view.colorPixelFormat = .bgra8Unorm
        view.framebufferOnly = true
        view.preferredFramesPerSecond = 30
        view.isPaused = false
        view.enableSetNeedsDisplay = false
        view.delegate = context.coordinator
        context.coordinator.configure(view: view)
        return view
    }

    func updateUIView(_ view: MTKView, context: Context) {
        context.coordinator.settings = settings
    }

    final class Renderer: NSObject, MTKViewDelegate {
        struct Uniforms {
            var time: Float
            var aspect: Float
            var scale: Float
            var separation: Float
            var alignment: Float
            var distortion: Float
        }

        var settings: LensSettings
        private var pipeline: MTLRenderPipelineState?
        private var commandQueue: MTLCommandQueue?
        private var startTime = CACurrentMediaTime()

        init(settings: LensSettings) { self.settings = settings }

        func configure(view: MTKView) {
            guard let device = view.device,
                  let library = device.makeDefaultLibrary(),
                  let vertex = library.makeFunction(name: "nexusVertex"),
                  let fragment = library.makeFunction(name: "nexusFragment") else { return }
            commandQueue = device.makeCommandQueue()
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.vertexFunction = vertex
            descriptor.fragmentFunction = fragment
            descriptor.colorAttachments[0].pixelFormat = view.colorPixelFormat
            pipeline = try? device.makeRenderPipelineState(descriptor: descriptor)
        }

        func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

        func draw(in view: MTKView) {
            guard let pipeline, let drawable = view.currentDrawable,
                  let pass = view.currentRenderPassDescriptor,
                  let commandBuffer = commandQueue?.makeCommandBuffer(),
                  let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: pass) else { return }
            let bounds = view.drawableSize
            var uniforms = Uniforms(time: Float(CACurrentMediaTime() - startTime),
                                    aspect: Float(bounds.width / max(bounds.height, 1)),
                                    scale: settings.scale,
                                    separation: settings.separation,
                                    alignment: settings.verticalAlignment,
                                    distortion: settings.distortion)
            encoder.setRenderPipelineState(pipeline)
            encoder.setFragmentBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 0)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            encoder.endEncoding()
            commandBuffer.present(drawable)
            commandBuffer.commit()
        }
    }
}
