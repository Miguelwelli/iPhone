//  Theme.swift
//  MGPlay
//
//  Shared visual language: dark cards, rounded rows, green sliders,
//  styled like the reference mockups.
//

import SwiftUI

enum Theme {
    static let background = Color(red: 0.02, green: 0.02, blue: 0.02)
    static let card = Color(red: 0.09, green: 0.09, blue: 0.10)
    static let cardStroke = Color.white.opacity(0.07)
    static let iconBackground = Color(red: 0.16, green: 0.16, blue: 0.17)
    static let accent = Color(red: 0.35, green: 0.78, blue: 0.25)   // slider green
    static let danger = Color(red: 1.0, green: 0.36, blue: 0.36)
    static let secondaryText = Color(red: 0.62, green: 0.62, blue: 0.65)
    static let sectionHeader = Color(red: 0.55, green: 0.55, blue: 0.58)
}

// MARK: - Section header

struct SectionHeader: View {
    let title: String
    var body: some View {
        Text(title.uppercased())
            .font(.system(size: 15, weight: .bold))
            .foregroundColor(Theme.sectionHeader)
            .kerning(1.5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 36)
            .padding(.top, 26)
            .padding(.bottom, 10)
    }
}

// MARK: - Card container

struct Card<Content: View>: View {
    let content: Content
    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }
    var body: some View {
        VStack(spacing: 0) { content }
            .background(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(Theme.card)
                    .overlay(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .stroke(Theme.cardStroke, lineWidth: 1)
                    )
            )
            .padding(.horizontal, 20)
    }
}

// MARK: - Icon badge

struct IconBadge: View {
    let systemName: String
    var tint: Color = .white
    var background: Color = Theme.iconBackground
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(background)
                .frame(width: 46, height: 46)
            Image(systemName: systemName)
                .font(.system(size: 20, weight: .medium))
                .foregroundColor(tint)
        }
    }
}

// MARK: - Settings row

struct SettingsRow: View {
    let icon: String
    let title: String
    var subtitle: String? = nil
    var value: String? = nil
    var iconTint: Color = .white
    var iconBackground: Color = Theme.iconBackground
    var titleColor: Color = .white
    var showChevron: Bool = true
    var action: (() -> Void)? = nil

    var body: some View {
        Button(action: { action?() }) {
            HStack(spacing: 16) {
                IconBadge(systemName: icon, tint: iconTint, background: iconBackground)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 21, weight: .bold))
                        .foregroundColor(titleColor)
                    if let subtitle = subtitle {
                        Text(subtitle)
                            .font(.system(size: 15, weight: .medium))
                            .foregroundColor(Theme.secondaryText)
                    }
                }
                Spacer()
                if let value = value {
                    Text(value)
                        .font(.system(size: 18, weight: .regular))
                        .foregroundColor(Theme.secondaryText)
                }
                if showChevron {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(Theme.secondaryText)
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Divider inset like the reference

struct RowDivider: View {
    var body: some View {
        Rectangle()
            .fill(Color.white.opacity(0.06))
            .frame(height: 1)
            .padding(.leading, 80)
    }
}

// MARK: - Green slider

struct GreenSlider: View {
    let label: String
    @Binding var value: Double
    var range: ClosedRange<Double> = 0...100
    var displayPercent: Bool = true

    var body: some View {
        HStack(spacing: 12) {
            Text(label)
                .font(.system(size: 17, weight: .bold))
                .foregroundColor(.white)
                .lineLimit(1)
                .frame(width: 110, alignment: .leading)
            Slider(value: $value, in: range)
                .tint(Theme.accent)
            Text(displayPercent ? "\(Int(value))%" : "\(Int(value))")
                .font(.system(size: 17, weight: .bold))
                .foregroundColor(.white)
                .frame(width: 62, alignment: .trailing)
        }
    }
}

// MARK: - Toggle row

struct ToggleRow: View {
    let title: String
    @Binding var isOn: Bool
    var body: some View {
        HStack {
            Text(title)
                .font(.system(size: 19, weight: .bold))
                .foregroundColor(.white)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
            Toggle("", isOn: $isOn)
                .labelsHidden()
                .tint(Theme.accent)
        }
    }
}

// MARK: - Menu row (value + chevron)

struct MenuValueRow: View {
    let title: String
    let value: String
    var body: some View {
        HStack {
            Text(title)
                .font(.system(size: 19, weight: .bold))
                .foregroundColor(.white)
            Spacer()
            Text(value)
                .font(.system(size: 18))
                .foregroundColor(Theme.secondaryText)
            Image(systemName: "chevron.down")
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(Theme.secondaryText)
        }
    }
}
