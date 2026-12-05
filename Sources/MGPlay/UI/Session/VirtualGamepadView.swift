//  VirtualGamepadView.swift
//  Mg Play
//
//  On-screen DualShock-style controls with press/release events.
//

import SwiftUI

struct VirtualGamepadView: View {
    @Binding var state: ControllerState
    var opacity: Double
    var scale: CGFloat

    var body: some View {
        GeometryReader { _ in
            ZStack {
                // Left cluster: stick + d-pad
                HStack(alignment: .bottom) {
                    AnalogStick { x, y in
                        state.leftX = stickValue(x)
                        state.leftY = stickValue(y)
                    }
                    .frame(width: 128 * scale, height: 128 * scale)

                    DPadView(state: $state)
                        .frame(width: 148 * scale, height: 148 * scale)
                }
                .padding(.leading, 30 * scale)
                .padding(.bottom, 24 * scale)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)

                // Right cluster: face buttons + stick
                HStack(alignment: .bottom) {
                    VStack(spacing: 10 * scale) {
                        HStack(spacing: 32 * scale) {
                            PadButton(label: "✕", button: .cross, state: $state)
                            PadButton(label: "△", button: .pyramid, state: $state)
                        }
                        HStack(spacing: 32 * scale) {
                            PadButton(label: "□", button: .box, state: $state)
                            PadButton(label: "○", button: .moon, state: $state)
                        }
                    }
                    AnalogStick { x, y in
                        state.rightX = stickValue(x)
                        state.rightY = stickValue(y)
                    }
                    .frame(width: 128 * scale, height: 128 * scale)
                }
                .padding(.trailing, 30 * scale)
                .padding(.bottom, 24 * scale)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)

                // Shoulders / triggers
                VStack {
                    HStack {
                        VStack(spacing: -8 * scale) {
                            TriggerButton(label: "L2", isL2: true, state: $state)
                            ShoulderButton(label: "L1", button: .l1, state: $state)
                        }
                        Spacer()
                        VStack(spacing: -8 * scale) {
                            TriggerButton(label: "R2", isL2: false, state: $state)
                            ShoulderButton(label: "R1", button: .r1, state: $state)
                        }
                    }
                    Spacer()
                }
                .padding(.horizontal, 26 * scale)
                .padding(.top, 12 * scale)

                // Center buttons
                VStack {
                    Spacer()
                    HStack(spacing: 38 * scale) {
                        SmallPadButton(icon: "square.and.arrow.down", button: .share, state: $state)
                        SmallPadButton(icon: "capsule.portrait", button: .touchpad, state: $state)
                        SmallPadButton(icon: "playstation.logo", button: .ps, state: $state)
                        SmallPadButton(icon: "line.3.horizontal", button: .options, state: $state)
                    }
                    .padding(.bottom, 10 * scale)
                }
            }
        }
        .opacity(opacity)
    }

    private func stickValue(_ v: Float) -> Int16 {
        let clamped = max(-1, min(1, v))
        return Int16(clamping: Int(clamped * 32767))
    }
}

// MARK: - Analog stick

struct AnalogStick: View {
    var onChange: (Float, Float) -> Void = { _, _ in }
    @State private var offset: CGSize = .zero

    var body: some View {
        GeometryReader { geo in
            let radius = geo.size.width / 2
            ZStack {
                Circle()
                    .fill(Color.white.opacity(0.09))
                    .overlay(Circle().stroke(Theme.accent.opacity(0.35), lineWidth: 2))
                Circle()
                    .fill(Color.white.opacity(0.28))
                    .frame(width: geo.size.width * 0.46, height: geo.size.width * 0.46)
                    .offset(offset)
            }
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let dx = value.translation.width
                        let dy = value.translation.height
                        let dist = sqrt(dx * dx + dy * dy)
                        let maxDist = radius * 0.62
                        let clamped = dist > maxDist ? maxDist / dist : 1
                        offset = CGSize(width: dx * clamped, height: dy * clamped)
                        onChange(Float((dx * clamped) / maxDist), Float((dy * clamped) / maxDist))
                    }
                    .onEnded { _ in
                        withAnimation(.spring(response: 0.18, dampingFraction: 0.7)) {
                            offset = .zero
                        }
                        onChange(0, 0)
                    }
            )
        }
    }
}

// MARK: - D-pad

struct DPadView: View {
    @Binding var state: ControllerState

    var body: some View {
        ZStack {
            dpadButton("chevron.up", button: .dpadUp).offset(y: -48)
            dpadButton("chevron.down", button: .dpadDown).offset(y: 48)
            dpadButton("chevron.left", button: .dpadLeft).offset(x: -48)
            dpadButton("chevron.right", button: .dpadRight).offset(x: 48)
            RoundedRectangle(cornerRadius: 13)
                .fill(Color.white.opacity(0.10))
                .frame(width: 42, height: 42)
        }
    }

    private func dpadButton(_ icon: String, button: ControllerButton) -> some View {
        PressButton(size: 54) { pressed in
            if pressed {
                state.buttons |= button.rawValue
            } else {
                state.buttons &= ~button.rawValue
            }
        } label: {
            Image(systemName: icon)
                .font(.system(size: 21, weight: .heavy))
                .foregroundColor(.white)
        }
    }
}

// MARK: - Buttons

struct PadButton: View {
    let label: String
    let button: ControllerButton
    @Binding var state: ControllerState

    var body: some View {
        PressButton(size: 60) { pressed in
            if pressed {
                state.buttons |= button.rawValue
            } else {
                state.buttons &= ~button.rawValue
            }
        } label: {
            Text(label)
                .font(.system(size: 25, weight: .bold))
                .foregroundColor(.white)
        }
    }
}

struct ShoulderButton: View {
    let label: String
    let button: ControllerButton
    @Binding var state: ControllerState

    var body: some View {
        PressButton(size: 92 * 1.0, height: 40, cornerRadius: 15) { pressed in
            if pressed {
                state.buttons |= button.rawValue
            } else {
                state.buttons &= ~button.rawValue
            }
        } label: {
            Text(label)
                .font(.system(size: 16, weight: .bold))
                .foregroundColor(.white)
        }
    }
}

struct TriggerButton: View {
    let label: String
    let isL2: Bool
    @Binding var state: ControllerState

    var body: some View {
        PressButton(size: 72, height: 32, cornerRadius: 13) { pressed in
            if isL2 { state.l2 = pressed ? 255 : 0 } else { state.r2 = pressed ? 255 : 0 }
        } label: {
            Text(label)
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(.white)
        }
    }
}

struct SmallPadButton: View {
    let icon: String
    let button: ControllerButton
    @Binding var state: ControllerState

    var body: some View {
        PressButton(size: 42) { pressed in
            if pressed {
                state.buttons |= button.rawValue
            } else {
                state.buttons &= ~button.rawValue
            }
        } label: {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .bold))
                .foregroundColor(.white)
        }
    }
}

/// A button that reports press/release (not just tap) and fires haptics.
struct PressButton<Label: View>: View {
    let size: CGFloat
    var height: CGFloat? = nil
    var cornerRadius: CGFloat = 0
    let callback: (Bool) -> Void
    let label: Label

    @State private var pressed = false

    init(size: CGFloat, height: CGFloat? = nil, cornerRadius: CGFloat = 0,
         callback: @escaping (Bool) -> Void,
         @ViewBuilder label: () -> Label) {
        self.size = size
        self.height = height
        self.cornerRadius = cornerRadius
        self.callback = callback
        self.label = label()
    }

    var body: some View {
        let h = height ?? size
        label
            .frame(width: size, height: h)
            .background(
                Group {
                    if cornerRadius > 0 {
                        RoundedRectangle(cornerRadius: cornerRadius)
                            .fill(Color.white.opacity(pressed ? 0.34 : 0.14))
                            .overlay(RoundedRectangle(cornerRadius: cornerRadius)
                                .stroke(Theme.accent.opacity(pressed ? 0.65 : 0.25), lineWidth: 1.5))
                    } else {
                        Circle()
                            .fill(Color.white.opacity(pressed ? 0.34 : 0.14))
                            .overlay(Circle().stroke(Theme.accent.opacity(pressed ? 0.65 : 0.25), lineWidth: 1.5))
                    }
                }
            )
            .scaleEffect(pressed ? 0.94 : 1.0)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        if !pressed {
                            pressed = true
                            Haptics.tap()
                            callback(true)
                        }
                    }
                    .onEnded { _ in
                        pressed = false
                        callback(false)
                    }
            )
    }
}
