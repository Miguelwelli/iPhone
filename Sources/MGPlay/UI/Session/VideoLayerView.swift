//  VideoLayerView.swift
//  Mg Play
//
//  UIViewRepresentable wrapping AVSampleBufferDisplayLayer (native
//  H.264 decode) with fit modes, brightness overlay and snapshots.
//

import SwiftUI
import AVFoundation
import CoreMedia
import UIKit

final class VideoLayerUIView: UIView {
    static override var layerClass: AnyClass { AVSampleBufferDisplayLayer.self }
    var displayLayer: AVSampleBufferDisplayLayer { layer as! AVSampleBufferDisplayLayer }

    private let brightnessOverlay = UIView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        displayLayer.videoGravity = .resizeAspect
        displayLayer.backgroundColor = UIColor.black.cgColor
        brightnessOverlay.isUserInteractionEnabled = false
        brightnessOverlay.backgroundColor = .clear
        addSubview(brightnessOverlay)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        brightnessOverlay.frame = bounds
    }

    func enqueue(_ sampleBuffer: CMSampleBuffer) {
        if displayLayer.status == .failed {
            displayLayer.flush()
        }
        displayLayer.enqueue(sampleBuffer)
    }

    func applyFit(_ mode: String) {
        switch mode {
        case "Fill":
            displayLayer.videoGravity = .resizeAspectFill
        case "Stretch":
            displayLayer.videoGravity = .resize
        default:
            displayLayer.videoGravity = .resizeAspect
        }
    }

    /// -50...50 — negative darkens, positive brightens (approximation).
    func applyBrightness(_ value: Double) {
        if value < 0 {
            brightnessOverlay.backgroundColor = UIColor.black.withAlphaComponent(CGFloat(-value / 130))
        } else {
            brightnessOverlay.backgroundColor = UIColor.white.withAlphaComponent(CGFloat(value / 220))
        }
    }

    /// Capture the currently displayed frame (Screenshot button).
    func snapshotImage() -> UIImage? {
        let format = UIGraphicsImageRendererFormat()
        format.scale = UIScreen.main.scale
        let renderer = UIGraphicsImageRenderer(bounds: bounds, format: format)
        return renderer.image { ctx in
            UIColor.black.setFill()
            ctx.fill(bounds)
            layer.render(in: ctx.cgContext)
        }
    }
}

/// Tiny holder bridging SwiftUI state to the UIView we render into.
final class VideoRenderer: ObservableObject {
    weak var layerView: VideoLayerUIView?

    @Published var fitMode: String = "Original" {
        didSet { layerView?.applyFit(fitMode) }
    }

    @Published var brightness: Double = 0 {
        didSet { layerView?.applyBrightness(brightness) }
    }

    func enqueue(_ sampleBuffer: CMSampleBuffer) {
        layerView?.enqueue(sampleBuffer)
    }
}

struct VideoLayerView: UIViewRepresentable {
    @ObservedObject var renderer: VideoRenderer

    func makeUIView(context: Context) -> VideoLayerUIView {
        let view = VideoLayerUIView()
        renderer.layerView = view
        view.applyFit(renderer.fitMode)
        view.applyBrightness(renderer.brightness)
        return view
    }

    func updateUIView(_ uiView: VideoLayerUIView, context: Context) {
        uiView.applyFit(renderer.fitMode)
        uiView.applyBrightness(renderer.brightness)
    }

    static func dismantleUIView(_ uiView: VideoLayerUIView, coordinator: ()) {
        uiView.removeFromSuperview()
    }
}
