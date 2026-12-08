import Combine
import CoreMotion
import GameController
import Foundation

@MainActor
final class DeviceCapabilities: ObservableObject {
    @Published private(set) var controllerName: String?
    @Published private(set) var pitch = 0.0
    @Published private(set) var roll = 0.0
    @Published private(set) var calibration = (pitch: 0.0, roll: 0.0)
    @Published private(set) var sensitivity = 1.0

    private var rawPitch = 0.0
    private var rawRoll = 0.0
    private let motion = CMMotionManager()
    private var controllerTokens: [NSObjectProtocol] = []

    init() {
        controllerTokens.append(NotificationCenter.default.addObserver(forName: .GCControllerDidConnect, object: nil, queue: .main) { [weak self] _ in self?.refreshController() })
        controllerTokens.append(NotificationCenter.default.addObserver(forName: .GCControllerDidDisconnect, object: nil, queue: .main) { [weak self] _ in self?.refreshController() })
        refreshController()
        if motion.isDeviceMotionAvailable {
            motion.deviceMotionUpdateInterval = 1.0 / 30.0
            motion.startDeviceMotionUpdates(to: .main) { [weak self] sample, _ in
                guard let attitude = sample?.attitude else { return }
                Task { @MainActor in
                    guard let self else { return }
                    self.rawPitch = attitude.pitch
                    self.rawRoll = attitude.roll
                    self.pitch = (self.rawPitch - self.calibration.pitch) * self.sensitivity
                    self.roll = (self.rawRoll - self.calibration.roll) * self.sensitivity
                }
            }
        }
    }

    func calibrate() {
        calibration = (rawPitch, rawRoll)
        pitch = 0
        roll = 0
    }
    func setSensitivity(_ value: Double) {
        sensitivity = value
        pitch = (rawPitch - calibration.pitch) * value
        roll = (rawRoll - calibration.roll) * value
    }

    private func refreshController() {
        controllerName = GCController.controllers().first?.vendorName ?? (GCController.controllers().isEmpty ? nil : "Controle GameController")
    }

    deinit {
        motion.stopDeviceMotionUpdates()
        controllerTokens.forEach(NotificationCenter.default.removeObserver)
    }
}
