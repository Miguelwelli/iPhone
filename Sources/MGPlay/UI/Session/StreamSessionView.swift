//  StreamSessionView.swift
//  Mg Play
//
//  Full-screen streaming: video, touchpad-on-screen, virtual gamepad,
//  session panel and capture actions.
//

import SwiftUI
import Combine
import GameController
import Photos
import ReplayKit
import AVFoundation

struct StreamSessionView: View {
    let console: PairedConsole
    @EnvironmentObject var settings: SettingsStore
    @EnvironmentObject var toast: ToastCenter
    @Environment(\.dismiss) private var dismiss

    @StateObject private var session = RemoteSession()
    @StateObject private var renderer = VideoRenderer()
    @State private var padState = ControllerState.idle
    @State private var showMenu = false
    @State private var pinInput = ""
    @State private var showPinAlert = false
    @State private var isRecording = false
    @State private var showInfoAlert = false
    @State private var infoAlertText = ""

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            // Video + touchpad gestures
            GeometryReader { geo in
                VideoLayerView(renderer: renderer)
                    .ignoresSafeArea()
                    .overlay(
                        touchPadLayer(size: geo.size)
                    )
            }

            // Status overlays
            if case .failed(let message) = session.state {
                statusOverlay(icon: "exclamationmark.triangle.fill",
                              title: settings.t(.connectionFailed),
                              message: message)
            } else if case .connecting(let message) = session.state {
                connectingOverlay(message)
            }

            // Virtual gamepad
            if session.state == .streaming {
                VirtualGamepadView(state: $padState,
                                   opacity: settings.gamepadOpacity / 100,
                                   scale: CGFloat(settings.gamepadScale / 100))
                    .onChange(of: padState) { newState in
                        session.setControllerState(newState)
                    }

                if settings.showOnScreenIndicator {
                    statsOverlay
                }
            }

            // Top bar
            VStack {
                HStack {
                    Button {
                        Haptics.tap()
                        session.stop()
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(.white)
                            .frame(width: 44, height: 44)
                            .background(Circle().fill(Color.black.opacity(0.55)))
                            .overlay(Circle().stroke(Color.white.opacity(0.15), lineWidth: 1))
                    }
                    .buttonStyle(.plain)

                    Spacer()

                    Button {
                        Haptics.tap()
                        withAnimation(.easeOut(duration: 0.18)) { showMenu.toggle() }
                    } label: {
                        Image(systemName: showMenu ? "xmark" : "slider.horizontal.3")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(.white)
                            .frame(width: 44, height: 44)
                            .background(Circle().fill(Color.black.opacity(0.55)))
                            .overlay(Circle().stroke(Color.white.opacity(0.15), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 18)
                .padding(.top, 54)
                Spacer()
            }

            // Session panel
            if showMenu {
                VStack {
                    Spacer()
                    SessionMenuView(
                        session: session,
                        isRecording: isRecording,
                        onScreenshot: { takeScreenshot() },
                        onRecord: { toggleRecording() },
                        onPSHome: { session.goHome() },
                        onQuit: {
                            session.stop()
                            dismiss()
                        })
                    .environmentObject(settings)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 12)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
        .onAppear { start() }
        .onDisappear { session.stop() }
        .onChange(of: session.needsLoginPin) { needed in
            if needed { showPinAlert = true }
        }
        .onChange(of: settings.volume) { session.setVolume(Float($0 / 100)) }
        .onChange(of: settings.imageBrightness) { renderer.brightness = $0 }
        .onChange(of: settings.fitMode) { renderer.fitMode = $0 }
        .alert("PIN", isPresented: $showPinAlert) {
            TextField("PIN", text: $pinInput)
                .keyboardType(.numberPad)
            Button(settings.t(.ok)) {
                session.submitLoginPin(pinInput)
                pinInput = ""
            }
            Button(settings.t(.cancel), role: .cancel) {
                session.stop()
                dismiss()
            }
        } message: {
            Text(settings.t(.pairingCode))
        }
        .alert(settings.t(.errorTitle), isPresented: $showInfoAlert) {
            Button(settings.t(.ok), role: .cancel) {}
        } message: {
            Text(infoAlertText)
        }
    }

    // MARK: - Touchpad on screen

    private func touchPadLayer(size: CGSize) -> some View {
        Color.clear
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        guard settings.gameTouch != .off else { return }
                        guard size.width > 0, size.height > 0 else { return }
                        var s = padState
                        s.touchActive = true
                        s.touchId = 0
                        s.touchX = UInt16(max(0, min(1919, Int(value.location.x / size.width * 1919))))
                        s.touchY = UInt16(max(0, min(941, Int(value.location.y / size.height * 941))))
                        padState = s
                    }
                    .onEnded { _ in
                        guard settings.gameTouch != .off else { return }
                        var s = padState
                        s.touchActive = false
                        padState = s
                    }
            )
    }

    // MARK: - Start

    private func start() {
        session.onSampleBuffer = { sb in
            renderer.enqueue(sb)
        }
        renderer.fitMode = settings.fitMode
        renderer.brightness = settings.imageBrightness

        configureAudio()

        let sessionSettings = RemoteSession.SessionSettings(
            profile: settings.videoQuality.profile,
            volume: Float(settings.volume / 100))
        session.start(console: console, settings: sessionSettings)

        setupPhysicalControllers()
    }

    private func configureAudio() {
        var options: AVAudioSession.CategoryOptions = []
        if settings.playWithOtherApps {
            options.insert(.mixWithOthers)
        }
        if settings.highQualityBluetooth {
            options.insert(.allowBluetoothA2DP)
        } else {
            options.insert(.allowBluetooth)
        }
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: options)
        try? AVAudioSession.sharedInstance().setActive(true)
    }

    // MARK: - Physical controllers

    private func setupPhysicalControllers() {
        guard settings.physicalControllerEnabled else { return }
        NotificationCenter.default.addObserver(
            forName: .GCControllerDidConnect, object: nil, queue: .main) { _ in
                pollControllers()
            }
        GCController.startWirelessControllerDiscovery {}
        Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { timer in
            switch session.state {
            case .failed, .idle:
                timer.invalidate()
            default:
                pollControllers()
            }
        }
    }

    private func pollControllers() {
        guard let controller = GCController.controllers().first else { return }
        let extended = controller.extendedGamepad
        var newState = ControllerState.idle
        if let dpad = extended?.dpad {
            if dpad.up.isPressed { newState.buttons |= ControllerButton.dpadUp.rawValue }
            if dpad.down.isPressed { newState.buttons |= ControllerButton.dpadDown.rawValue }
            if dpad.left.isPressed { newState.buttons |= ControllerButton.dpadLeft.rawValue }
            if dpad.right.isPressed { newState.buttons |= ControllerButton.dpadRight.rawValue }
        }
        if let buttons = extended {
            if buttons.buttonA.isPressed { newState.buttons |= ControllerButton.cross.rawValue }
            if buttons.buttonB.isPressed { newState.buttons |= ControllerButton.moon.rawValue }
            if buttons.buttonX.isPressed { newState.buttons |= ControllerButton.box.rawValue }
            if buttons.buttonY.isPressed { newState.buttons |= ControllerButton.pyramid.rawValue }
            if buttons.leftShoulder.isPressed { newState.buttons |= ControllerButton.l1.rawValue }
            if buttons.rightShoulder.isPressed { newState.buttons |= ControllerButton.r1.rawValue }
            if buttons.leftThumbstickButton?.isPressed == true { newState.buttons |= ControllerButton.l3.rawValue }
            if buttons.rightThumbstickButton?.isPressed == true { newState.buttons |= ControllerButton.r3.rawValue }
            if buttons.buttonMenu.isPressed { newState.buttons |= ControllerButton.options.rawValue }
            if buttons.buttonOptions?.isPressed == true { newState.buttons |= ControllerButton.share.rawValue }
            newState.l2 = UInt8(clamping: Int(buttons.leftTrigger.value * 255))
            newState.r2 = UInt8(clamping: Int(buttons.rightTrigger.value * 255))
            newState.leftX = stickValue(buttons.leftThumbstick.xAxis.value)
            newState.leftY = stickValue(-buttons.leftThumbstick.yAxis.value)
            newState.rightX = stickValue(buttons.rightThumbstick.xAxis.value)
            newState.rightY = stickValue(-buttons.rightThumbstick.yAxis.value)
        }
        padState = newState
    }

    private func stickValue(_ v: Float) -> Int16 {
        Int16(clamping: Int(max(-1, min(1, v)) * 32767))
    }

    // MARK: - Capture

    private func takeScreenshot() {
        guard let image = renderer.layerView?.snapshotImage() else { return }
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else { return }
            PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.creationRequestForAsset(from: image)
            } completionHandler: { success, _ in
                DispatchQueue.main.async {
                    if success { toast.show(settings.t(.screenshotSaved)) }
                }
            }
        }
    }

    private func toggleRecording() {
        let recorder = RPScreenRecorder.shared()
        guard recorder.isAvailable else {
            infoAlertText = settings.t(.notAvailable)
            showInfoAlert = true
            return
        }
        if isRecording {
            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent("mgplay-\(Int(Date().timeIntervalSince1970)).mp4")
            recorder.stopRecording(withOutput: url) { error in
                DispatchQueue.main.async { isRecording = false }
                guard error == nil else { return }
                PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
                    guard status == .authorized || status == .limited else { return }
                    PHPhotoLibrary.shared().performChanges {
                        PHAssetCreationRequest.forAsset()
                            .addResource(with: .video, fileURL: url, options: nil)
                    } completionHandler: { success, _ in
                        DispatchQueue.main.async {
                            if success { toast.show(settings.t(.recordingSaved)) }
                        }
                    }
                }
            }
        } else {
            recorder.startRecording { error in
                DispatchQueue.main.async {
                    isRecording = (error == nil)
                    if error == nil { toast.show(settings.t(.recordingStarted)) }
                }
            }
        }
    }

    // MARK: - Overlays

    private func connectingOverlay(_ message: String) -> some View {
        ZStack {
            Color.black.opacity(0.72).ignoresSafeArea()
            VStack(spacing: 16) {
                ProgressView().scaleEffect(1.3).tint(Theme.accent)
                Text(message)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)
                Button(settings.t(.cancel)) {
                    session.stop()
                    dismiss()
                }
                .font(.system(size: 15, weight: .bold))
                .foregroundColor(Theme.textSecondary)
            }
            .padding(36)
        }
    }

    private func statusOverlay(icon: String, title: String, message: String) -> some View {
        ZStack {
            Color.black.opacity(0.82).ignoresSafeArea()
            VStack(spacing: 16) {
                Image(systemName: icon)
                    .font(.system(size: 40))
                    .foregroundColor(Theme.danger)
                Text(title)
                    .font(.system(size: 21, weight: .heavy))
                    .foregroundColor(.white)
                Text(message)
                    .font(.system(size: 15))
                    .foregroundColor(Theme.textSecondary)
                    .multilineTextAlignment(.center)
                ActionButton(title: settings.t(.close), style: .primary) {
                    session.stop()
                    dismiss()
                }
                .padding(.horizontal, 30)
            }
            .padding(36)
        }
    }

    private var statsOverlay: some View {
        VStack {
            Spacer()
            HStack(spacing: 12) {
                Text("\(session.statsFps) FPS")
                Text(String(format: "%.1f Mb/s", session.statsBitrateMbps))
            }
            .font(.system(size: 12, weight: .bold, design: .monospaced))
            .foregroundColor(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(Capsule().fill(Color.black.opacity(0.55)))
            .padding(.bottom, 36)
        }
    }
}
