import Combine
import Foundation

final class LensSettings: ObservableObject {
    @Published var scale: Float = 0.88
    @Published var separation: Float = 0.08
    @Published var verticalAlignment: Float = 0
    @Published var distortion: Float = 0.18
    @Published var stereoscopicRequested = false
}
