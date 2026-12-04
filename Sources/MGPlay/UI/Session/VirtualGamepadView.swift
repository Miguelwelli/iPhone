//  VirtualGamepadView.swift
//  MGPlay
//
//  On-screen DualShock-style controls: two analog sticks, d-pad,
//  face buttons, shoulders/triggers and the center buttons.
//

import SwiftUI

struct VirtualGamepadView: View {
    @Binding var state: ControllerState
    var opacity: Double
    var scale: CGFloat

    var body: some View {
        GeometryReader { geo in
            ZStack {
                // Left cluster
                HStack(alignment: .bottom) {
                    VStack(spacing: 18 * scale) {
                        AnalogStick(compact: false) { x, y in
                            state.leftX = stickValue(x)
                            state.leftY = stickValue(y)
                        }
                        .frame(width: 130 * scale, height: 130 * scale)
                    }
                    DPadView(state: $state)
                        .frame(width: 150 * scale, height: 150 * scale)
                }
                .padding(.leading, 34 * scale)
                .padding(.bottom, 26 * scale)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)

                // Right cluster
                HStack(alignment: .bottom) {
                    VStack(spacing: 10 * scale) {
                        HStack(spacing: 34 * scale) {
                            PadButton(label: "✕", button: .cross, state: $state)
                            PadButton(label: "△", button: .pyramid, state: $state)
                        }
                        HStack(spacing: 34 * scale) {
                            PadButton(label: "□", button: .box, state: $state)
                            PadButton(label: "○", button: .moon, state: $state)
                        }
                    }
                    AnalogStick(compact: false) { x, y in
                        state.rightX = stickValue(x)
                        state.rightY = stickValue(y)
                    }
                    .frame(width: 130 * scale, height: 130 * scale)
                }
                .padding(.trailing, 34 * scale)
                .padding(.bottom, 26 * scale)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)

                // Shoulders (top corners)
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
                .padding(.horizontal, 30 * scale)
                .padding(.top, 16 * scale)

                // Center buttons
                VStack {
                    Spacer()
                    HStack(spacing: 42 * scale) {
                        SmallPadButton(icon: "square.and.arrow.down", button: .share, state: $state)
                        SmallPadButton(icon: "capsule.portrait", button: .touchpad, state: $state)
                        SmallPadButton(icon: "playstation.logo", button: .ps, state: $state)
                        SmallPadButton(icon: "line.3.horizontal", button: .options, state: $state)
                    }
                    .padding(.bottom, 12 * scale)
                }
            }
        }
        .opacity(opacity)
        .allowsHitTesting(true)
    }

    private func stickValue(_ v: Float) -> Int16 {
        let clamped = max(-1, min(1, v))
        return Int16(clamping: Int(clamped * 32767))
    }
}

// MARK: - Analog stick

struct AnalogStick: View {
    var compact: Bool
    var onChange: (Float, Float) -> Void = { _, _ in }
    @State private var offset: CGSize = .zero

    var body: some View {
        GeometryReader { geo in
            let radius = geo.size.width / 2
            ZStack {
                Circle()
                    .fill(Color.white.opacity(0.10))
                    .overlay(Circle().stroke(Color.white.opacity(0.25), lineWidth: 2))
                Circle()
                    .fill(Color.white.opacity(0.32))
                    .frame(width: geo.size.width * 0.48, height: geo.size.width * 0.48)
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
                        let nx = Float((dx * clamped) / maxDist)
                        let ny = Float((dy * clamped) / maxDist)
                        onChange(nx, ny)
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
            dpadButton("chevron.up", button: .dpadUp)
                .offset(y: -50)
            dpadButton("chevron.down", button: .dpadDown)
                .offset(y: 50)
            dpadButton("chevron.left", button: .dpadLeft)
                .offset(x: -50)
            dpadButton("chevron.right", button: .dpadRight)
                .offset(x: 50)
            RoundedRectangle(cornerRadius: 14)
                .fill(Color.white.opacity(0.12))
                .frame(width: 44, height: 44)
        }
    }

    private func dpadButton(_ icon: String, button: ControllerButton) -> some View {
        PressButton(size: 56) { pressed in
            if pressed {
                state.buttons |= button.rawValue
            } else {
                state.buttons &= ~button.rawValue
            }
        } label: {
            Image(systemName: icon)
                .font(.system(size: 22, weight: .heavy))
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
        PressButton(size: 62) { pressed in
            if pressed {
                state.buttons |= button.rawValue
            } else {
                state.buttons &= ~button.rawValue
            }
        } label: {
            Text(label)
                .font(.system(size: 26, weight: .bold))
                .foregroundColor(.white)
        }
    }
}

struct ShoulderButton: View {
    let label: String
    let button: ControllerButton
    @Binding var state: ControllerState

    var body: some View {
        PressButton(size: 96, height: 42, cornerRadius: 16) { pressed in
            if pressed {
                state.buttons |= button.rawValue
            } else {
                state.buttons &= ~button.rawValue
            }
        } label: {
            Text(label)
                .font(.system(size: 17, weight: .bold))
                .foregroundColor(.white)
        }
    }
}

struct TriggerButton: View {
    let label: String
    let isL2: Bool
    @Binding var state: ControllerState

    var body: some View {
        PressButton(size: 74, height: 34, cornerRadius: 14) { pressed in
            if isL2 { state.l2 = pressed ? 255 : 0 } else { state.r2 = pressed ? 255 : 0 }
        } label: {
            Text(label)
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(.white)
        }
    }
}

struct SmallPadButton: View {
    let icon: String
    let button: ControllerButton
    @Binding var state: ControllerState

    var body: some View {
        PressButton(size: 44) { pressed in
            if pressed {
                state.buttons |= button.rawValue
            } else {
                state.buttons &= ~button.rawValue
            }
        } label: {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .bold))
                .foregroundColor(.white)
        }
    }
}

/// A button that reports press/release (not just tap).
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
                            .fill(Color.white.opacity(pressed ? 0.38 : 0.16))
                    } else {
                        Circle()
                            .fill(Color.white.opacity(pressed ? 0.38 : 0.16))
                    }
                }
            )
            .scaleEffect(pressed ? 0.94 : 1.0)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        if !pressed {
                            pressed = true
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
