//  VideoLayerView.swift
//  MGPlay
//
//  UIViewRepresentable wrapping AVSampleBufferDisplayLayer for
//  low-latency video rendering of decoded pixel buffers.
//

import SwiftUI
import AVFoundation
import CoreVideo

final class VideoLayerUIView: UIView {
    static override var layerClass: AnyClass { AVSampleBufferDisplayLayer.self }
    var displayLayer: AVSampleBufferDisplayLayer { layer as! AVSampleBufferDisplayLayer }

    private var lastPresentationTime = CMTime.zero

    override init(frame: CGRect) {
        super.init(frame: frame)
        displayLayer.videoGravity = .resizeAspect
        displayLayer.backgroundColor = UIColor.black.cgColor
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func enqueue(pixelBuffer: CVPixelBuffer) {
        if displayLayer.status == .failed {
            displayLayer.flush()
        }
        var sampleBuffer: CMSampleBuffer?
        var timing = CMSampleTimingInfo(duration: CMTime(value: 1, timescale: 60),
                                        presentationTimeStamp: lastPresentationTime,
                                        decodeTimeStamp: .invalid)
        lastPresentationTime = CMTimeAdd(lastPresentationTime, CMTime(value: 1, timescale: 60))
        var formatDescription: CMVideoFormatDescription?
        let fmtStatus = CMVideoFormatDescriptionCreateForImageBuffer(
            allocator: kCFAllocatorDefault,
            imageBuffer: pixelBuffer,
            formatDescriptionOut: &formatDescription)
        guard fmtStatus == noErr, let formatDescription else { return }
        let status = CMSampleBufferCreateReadyWithImageBuffer(
            allocator: kCFAllocatorDefault,
            imageBuffer: pixelBuffer,
            formatDescription: formatDescription,
            sampleTiming: &timing,
            sampleBufferOut: &sampleBuffer)
        guard status == noErr, let buffer = sampleBuffer else { return }
        if displayLayer.isReadyForMoreMediaData {
            displayLayer.enqueue(buffer)
        }
    }
}

/// Tiny holder bridging SwiftUI state to the UIView we render into.
final class VideoRenderer: ObservableObject {
    weak var layerView: VideoLayerUIView?

    func enqueue(_ pixelBuffer: CVPixelBuffer) {
        layerView?.enqueue(pixelBuffer: pixelBuffer)
    }
}

struct VideoLayerView: UIViewRepresentable {
    @ObservedObject var renderer: VideoRenderer

    func makeUIView(context: Context) -> VideoLayerUIView {
        let view = VideoLayerUIView()
        renderer.layerView = view
        return view
    }

    func updateUIView(_ uiView: VideoLayerUIView, context: Context) {}

    static func dismantleUIView(_ uiView: VideoLayerUIView, coordinator: ()) {
        uiView.removeFromSuperview()
    }
}
