//  StreamSessionView.swift
//  MGPlay
//
//  Full-screen streaming: video layer + virtual gamepad + session menu.
//

import SwiftUI
import Combine
import GameController

struct StreamSessionView: View {
    let console: PairedConsole
    @EnvironmentObject var settings: SettingsStore
    @Environment(\.dismiss) private var dismiss

    @StateObject private var session = RemoteSession()
    @State private var padState = ControllerState.idle
    @State private var showMenu = false
    @State private var showEditController = false
    @State private var pinInput = ""
    @State private var showPinAlert = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            // Video
            VideoLayerView(renderer: renderer)
                .ignoresSafeArea()

            // Failure overlay
            if case .failed(let message) = session.state {
                failureOverlay(message)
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
                    onScreenIndicator
                }
            }

            // Menu trigger button
            VStack {
                HStack {
                    Spacer()
                    Button {
                        withAnimation(.easeOut(duration: 0.15)) { showMenu.toggle() }
                    } label: {
                        Image(systemName: showMenu ? "xmark" : "ellipsis")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(.white)
                            .frame(width: 48, height: 48)
                            .background(Circle().fill(Color.black.opacity(0.55)))
                            .overlay(Circle().stroke(Color.white.opacity(0.18), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 60)
                    .padding(.trailing, 18)
                }
                Spacer()
            }

            // Session menu panel
            if showMenu {
                HStack {
                    Spacer()
                    SessionMenuView(
                        consoleName: console.nickname,
                        isPresented: $showMenu,
                        settings: settings,
                        session: session,
                        onQuit: {
                            session.stop()
                            dismiss()
                        },
                        onEditController: {
                            showMenu = false
                            showEditController = true
                        },
                        onPSMenu: {
                            session.goHome()
                        })
                    .padding(.trailing, 12)
                }
                .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
        .onAppear {
            start()
        }
        .onDisappear {
            session.stop()
        }
        .onChange(of: session.needsLoginPin) { needed in
            if needed { showPinAlert = true }
        }
        .alert("Console login PIN", isPresented: $showPinAlert) {
            TextField("PIN", text: $pinInput)
                .keyboardType(.numberPad)
            Button("Send") {
                session.submitLoginPin(pinInput)
                pinInput = ""
            }
            Button("Cancel", role: .cancel) {
                session.stop()
                dismiss()
            }
        } message: {
            Text("Your PS4 requires a login PIN to start Remote Play.")
        }
        .sheet(isPresented: $showEditController) {
            VirtualGamepadSettingsView(settings: settings)
        }
    }

    // MARK: - Start

    private func start() {
        session.onPixelBuffer = { pb in
            renderer.enqueue(pb)
        }
        let sessionSettings = RemoteSession.SessionSettings(
            profile: settings.videoQuality.profile,
            volume: Float(settings.volume / 100))
        session.start(console: console, settings: sessionSettings)

        setupPhysicalControllers()
    }

    @StateObject private var renderer = VideoRenderer()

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

    // MARK: - Overlays

    private func connectingOverlay(_ message: String) -> some View {
        ZStack {
            Color.black.opacity(0.75).ignoresSafeArea()
            VStack(spacing: 18) {
                ProgressView()
                    .scaleEffect(1.4)
                    .tint(Theme.accent)
                Text(message)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)
                Button("Cancel") {
                    session.stop()
                    dismiss()
                }
                .font(.system(size: 16, weight: .bold))
                .foregroundColor(Theme.secondaryText)
            }
            .padding(40)
        }
    }

    private func failureOverlay(_ message: String) -> some View {
        ZStack {
            Color.black.opacity(0.82).ignoresSafeArea()
            VStack(spacing: 18) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 42))
                    .foregroundColor(Theme.danger)
                Text("Connection failed")
                    .font(.system(size: 22, weight: .heavy))
                    .foregroundColor(.white)
                Text(message)
                    .font(.system(size: 16))
                    .foregroundColor(Theme.secondaryText)
                    .multilineTextAlignment(.center)
                Button {
                    session.stop()
                    dismiss()
                } label: {
                    Text("Close")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(.black)
                        .padding(.horizontal, 34)
                        .padding(.vertical, 13)
                        .background(Capsule().fill(Theme.accent))
                }
                .buttonStyle(.plain)
            }
            .padding(40)
        }
    }

    private var onScreenIndicator: some View {
        VStack {
            Spacer()
            HStack(spacing: 14) {
                Text("\(session.statsFps) FPS")
                Text(String(format: "%.1f Mb/s", session.statsBitrateMbps))
            }
            .font(.system(size: 13, weight: .bold, design: .monospaced))
            .foregroundColor(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(Capsule().fill(Color.black.opacity(0.55)))
            .padding(.bottom, 40)
        }
    }
}
