//  SessionMenuView.swift
//  Mg Play
//
//  In-game panel — only controls with real effects.
//

import SwiftUI

struct SessionMenuView: View {
    @EnvironmentObject var settings: SettingsStore
    @ObservedObject var session: RemoteSession
    var isRecording: Bool
    var onScreenshot: () -> Void
    var onRecord: () -> Void
    var onPSHome: () -> Void
    var onQuit: () -> Void

    @State private var tab = 0

    var body: some View {
        VStack(spacing: 14) {
            SegmentedTabs(items: [settings.t(.controlsTab), settings.t(.displayTab), settings.t(.sessionTab)],
                          selection: $tab)

            ScrollView {
                VStack(spacing: 12) {
                    switch tab {
                    case 0: controlsTab
                    case 1: displayTab
                    default: sessionTab
                    }
                }
            }
            .frame(maxHeight: 380)

            ActionButton(title: settings.t(.quit), icon: "rectangle.portrait.and.arrow.right",
                         style: .danger, action: onQuit)
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color(red: 0.13, green: 0.13, blue: 0.17))
                .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke(Color.white.opacity(0.10), lineWidth: 1))
                .shadow(color: .black.opacity(0.6), radius: 26, y: 10)
        )
    }

    // MARK: - Controls

    private var controlsTab: some View {
        VStack(spacing: 12) {
            CardBox {
                VStack(spacing: 12) {
                    ValueSlider(label: settings.t(.volume), value: $settings.volume)
                    RowDivider()
                    ToggleRow(title: settings.t(.touchControls), isOn: Binding(
                        get: { settings.gameTouch != .off },
                        set: { settings.gameTouch = $0 ? .on : .off }
                    ))
                }
                .padding(14)
            }

            CardBox {
                HStack(spacing: 10) {
                    miniButton(icon: "camera", label: settings.t(.screenshot), action: onScreenshot)
                    miniButton(icon: isRecording ? "stop.circle.fill" : "record.circle",
                               label: isRecording ? settings.t(.recordStop) : settings.t(.recordStart),
                               action: onRecord)
                    miniButton(icon: "circle.grid.cross", label: settings.t(.psHome), action: onPSHome)
                }
                .padding(14)
            }
        }
    }

    private func miniButton(icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            VStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(width: 52, height: 52)
                    .background(Circle().fill(Theme.accent.opacity(0.22)))
                Text(label)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundColor(Theme.textSecondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Display

    private var displayTab: some View {
        VStack(spacing: 12) {
            CardBox {
                VStack(spacing: 16) {
                    ValueSlider(label: settings.t(.brightness),
                                value: Binding(
                                    get: { settings.imageBrightness + 50 },
                                    set: { settings.imageBrightness = $0 - 50 }),
                                range: 0...100)
                    RowDivider()
                    HStack {
                        Text(settings.t(.fitMode))
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(Theme.textPrimary)
                        Spacer()
                        fitButton(title: settings.t(.fitOriginal), mode: "Original")
                        fitButton(title: settings.t(.fitFill), mode: "Fill")
                        fitButton(title: settings.t(.fitStretch), mode: "Stretch")
                    }
                }
                .padding(14)
            }

            CardBox {
                VStack(spacing: 16) {
                    ValueSlider(label: settings.t(.opacity), value: $settings.gamepadOpacity, range: 20...100)
                    RowDivider()
                    ValueSlider(label: settings.t(.size), value: $settings.gamepadScale, range: 70...130)
                }
                .padding(14)
            }
        }
    }

    private func fitButton(title: String, mode: String) -> some View {
        Button {
            Haptics.tap()
            settings.fitMode = mode
        } label: {
            Text(title)
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(settings.fitMode == mode ? .white : Theme.textSecondary)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Capsule().fill(settings.fitMode == mode ? Theme.accent : Color.white.opacity(0.08)))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Session

    private var sessionTab: some View {
        VStack(spacing: 12) {
            CardBox {
                VStack(alignment: .leading, spacing: 10) {
                    Text(settings.t(.playTime))
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(Theme.textSecondary)
                    Text(playTimeText)
                        .font(.system(size: 34, weight: .heavy, design: .rounded))
                        .foregroundColor(Theme.textPrimary)

                    RowDivider().padding(.vertical, 6)

                    Text(settings.t(.videoStats))
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(Theme.textSecondary)
                    Text(videoStatsText)
                        .font(.system(size: 15, weight: .semibold, design: .monospaced))
                        .foregroundColor(Theme.textPrimary)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            CardBox {
                ToggleRow(title: settings.t(.onScreenStats), isOn: $settings.showOnScreenIndicator)
            }
        }
    }

    private var playTimeText: String {
        let seconds = max(0, session.playSeconds)
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }

    private var videoStatsText: String {
        let fps = session.statsFps
        let mbps = String(format: "%.1f", session.statsBitrateMbps).replacingOccurrences(of: ".", with: ",")
        return "\(fps) FPS · \(mbps) Mb/s"
    }
}
