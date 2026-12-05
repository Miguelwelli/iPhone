//  DesignSystem.swift
//  Mg Play
//
//  Visual language and shared components. Dark graphite + electric
//  indigo. Every component here is a plain view — buttons are only ever
//  created by the screens themselves (never nested inside rows).
//

import SwiftUI
import UIKit

enum Theme {
    static let background = Color(red: 0.07, green: 0.07, blue: 0.09)
    static let card = Color(red: 0.11, green: 0.11, blue: 0.14)
    static let stroke = Color.white.opacity(0.07)
    static let accent = Color(red: 0.30, green: 0.49, blue: 1.0)      // electric indigo
    static let accentSoft = Color(red: 0.30, green: 0.49, blue: 1.0).opacity(0.16)
    static let textPrimary = Color.white
    static let textSecondary = Color(red: 0.62, green: 0.64, blue: 0.70)
    static let danger = Color(red: 1.0, green: 0.37, blue: 0.37)
    static let success = Color(red: 0.35, green: 0.78, blue: 0.42)
}

// MARK: - Haptics

enum Haptics {
    static var enabled = true

    static func tap() {
        guard enabled else { return }
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.impactOccurred()
    }
}

// MARK: - Toast

final class ToastCenter: ObservableObject {
    @Published var message: String?

    func show(_ text: String) {
        withAnimation(.easeOut(duration: 0.2)) { message = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.6) { [weak self] in
            withAnimation(.easeIn(duration: 0.25)) { self?.message = nil }
        }
    }
}

struct ToastView: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 15, weight: .semibold))
            .foregroundColor(.white)
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(Capsule().fill(Color(red: 0.18, green: 0.19, blue: 0.24)))
            .overlay(Capsule().stroke(Color.white.opacity(0.12), lineWidth: 1))
            .shadow(color: .black.opacity(0.45), radius: 14, y: 6)
            .padding(.bottom, 90)
    }
}

// MARK: - Card

struct CardBox<Content: View>: View {
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        VStack(spacing: 0) { content }
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Theme.card)
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .stroke(Theme.stroke, lineWidth: 1)
                    )
            )
            .padding(.horizontal, 20)
    }
}

// MARK: - Section title

struct SectionTitle: View {
    let text: String

    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 13, weight: .heavy))
            .kerning(1.2)
            .foregroundColor(Theme.textSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 24)
            .padding(.top, 24)
            .padding(.bottom, 10)
    }
}

// MARK: - Row (plain, non-interactive)

struct SettingRow: View {
    let icon: String
    let title: String
    var subtitle: String? = nil
    var value: String? = nil
    var tint: Color = Theme.accent
    var showChevron = true

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 17, weight: .semibold))
                .foregroundColor(tint)
                .frame(width: 38, height: 38)
                .background(RoundedRectangle(cornerRadius: 11).fill(tint.opacity(0.16)))

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(Theme.textPrimary)
                if let subtitle = subtitle {
                    Text(subtitle)
                        .font(.system(size: 13))
                        .foregroundColor(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            if let value = value {
                Text(value)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(Theme.textSecondary)
            }
            if showChevron {
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(Theme.textSecondary.opacity(0.7))
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
        .contentShape(Rectangle())
    }
}

struct RowDivider: View {
    var body: some View {
        Rectangle()
            .fill(Color.white.opacity(0.06))
            .frame(height: 1)
            .padding(.leading, 68)
    }
}

// MARK: - Buttons

/// Full-width filled action button (the only button style in the app).
struct ActionButton: View {
    let title: String
    var icon: String? = nil
    var style: Style = .primary
    var busy = false
    let action: () -> Void

    enum Style { case primary, secondary, danger }

    var body: some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            HStack(spacing: 8) {
                if busy {
                    ProgressView().tint(foreground)
                } else if let icon = icon {
                    Image(systemName: icon).font(.system(size: 16, weight: .bold))
                }
                Text(title).font(.system(size: 17, weight: .bold))
            }
            .foregroundColor(foreground)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .background(
                Capsule().fill(fill)
                    .overlay(Capsule().stroke(strokeColor, lineWidth: 1))
            )
        }
        .buttonStyle(.plain)
        .disabled(busy)
    }

    private var foreground: Color {
        switch style {
        case .primary: return .white
        case .secondary: return Theme.textPrimary
        case .danger: return Theme.danger
        }
    }

    private var fill: Color {
        switch style {
        case .primary: return Theme.accent
        case .secondary: return Theme.accentSoft
        case .danger: return Theme.danger.opacity(0.14)
        }
    }

    private var strokeColor: Color {
        switch style {
        case .primary: return Color.white.opacity(0.10)
        case .secondary: return Theme.accent.opacity(0.35)
        case .danger: return Theme.danger.opacity(0.35)
        }
    }
}

// MARK: - Slider / toggle rows

struct ValueSlider: View {
    let label: String
    @Binding var value: Double
    var range: ClosedRange<Double> = 0...100
    var displayPercent = true

    var body: some View {
        VStack(spacing: 6) {
            HStack {
                Text(label)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(Theme.textPrimary)
                Spacer()
                Text(displayPercent ? "\(Int(value))%" : "\(Int(value))")
                    .font(.system(size: 15, weight: .bold, design: .monospaced))
                    .foregroundColor(Theme.accent)
            }
            Slider(value: $value, in: range)
                .tint(Theme.accent)
        }
    }
}

struct ToggleRow: View {
    let title: String
    var subtitle: String? = nil
    @Binding var isOn: Bool

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(Theme.textPrimary)
                if let subtitle = subtitle {
                    Text(subtitle)
                        .font(.system(size: 12.5))
                        .foregroundColor(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            Toggle("", isOn: $isOn)
                .labelsHidden()
                .tint(Theme.accent)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}

// MARK: - Segmented tabs (used by the session menu)

struct SegmentedTabs: View {
    let items: [String]
    @Binding var selection: Int

    var body: some View {
        HStack(spacing: 4) {
            ForEach(items.indices, id: \.self) { index in
                Button {
                    Haptics.tap()
                    selection = index
                } label: {
                    Text(items[index])
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(selection == index ? .white : Theme.textSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(
                            RoundedRectangle(cornerRadius: 11)
                                .fill(selection == index ? Theme.accent : Color.clear)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color.white.opacity(0.06)))
    }
}
