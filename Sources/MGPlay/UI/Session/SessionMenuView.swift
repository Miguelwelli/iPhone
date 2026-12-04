//  SessionMenuView.swift
//  MGPlay
//
//  In-game overlay menu (Game / Image / Audio / Session tabs),
//  modeled after the reference mockups.
//

import SwiftUI

enum SessionMenuTab: String, CaseIterable {
    case game = "Game"
    case image = "Image"
    case audio = "Audio"
    case session = "Session"
}

struct SessionMenuView: View {
    let consoleName: String
    @Binding var isPresented: Bool
    @ObservedObject var settings: SettingsStore
    @ObservedObject var session: RemoteSession
    var onQuit: () -> Void
    var onEditController: () -> Void
    var onPSMenu: () -> Void

    @State private var tab: SessionMenuTab = .game

    var body: some View {
        VStack(spacing: 14) {
            header
            tabBar
            ScrollView {
                switch tab {
                case .game: gameTab
                case .image: imageTab
                case .audio: audioTab
                case .session: sessionTab
                }
            }
            .frame(maxHeight: 520)
            quitButton
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(Color(red: 0.11, green: 0.11, blue: 0.12))
                .overlay(
                    RoundedRectangle(cornerRadius: 26, style: .continuous)
                        .stroke(Color.white.opacity(0.10), lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.6), radius: 30, y: 12)
        )
        .frame(width: 380)
    }

    // MARK: - Header + tabs

    private var header: some View {
        HStack(spacing: 12) {
            Image(systemName: "playstation.logo")
                .font(.system(size: 22, weight: .semibold))
                .foregroundColor(Theme.accent)
            Text(consoleName)
                .font(.system(size: 22, weight: .heavy))
                .foregroundColor(.white)
            Spacer()
            Button {
                withAnimation(.easeOut(duration: 0.15)) { isPresented = false }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(.white)
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(Color.white.opacity(0.12)))
            }
            .buttonStyle(.plain)
        }
    }

    private var tabBar: some View {
        HStack(spacing: 4) {
            ForEach(SessionMenuTab.allCases, id: \.self) { t in
                Button {
                    withAnimation(.easeInOut(duration: 0.12)) { tab = t }
                } label: {
                    Text(t.rawValue)
                        .font(.system(size: 17, weight: .bold))
                        .foregroundColor(tab == t ? .white : Theme.secondaryText)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(
                            RoundedRectangle(cornerRadius: 14)
                                .fill(tab == t ? Color.white.opacity(0.14) : .clear)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(RoundedRectangle(cornerRadius: 18).fill(Color.black.opacity(0.28)))
    }

    // MARK: - Game tab

    private var gameTab: some View {
        VStack(spacing: 16) {
            HStack(spacing: 12) {
                actionCircle(icon: "mic", label: "Microphone") {}
                actionCircle(icon: "gamecontroller", label: "Controller") {}
                actionCircle(icon: "camera", label: "Screenshot") {}
                actionCircle(icon: "record.circle", label: "Record") {}
            }

            panel {
                HStack(spacing: 12) {
                    Image(systemName: "speaker.wave.2.fill")
                        .foregroundColor(.white)
                    Slider(value: $settings.volume, in: 0...100)
                        .tint(Theme.accent)
                        .onChange(of: settings.volume) { v in
                            session.setVolume(Float(v / 100))
                        }
                    Text("\(Int(settings.volume))%")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 56, alignment: .trailing)
                }
            }

            panel {
                Picker(selection: $settings.gameTouch) {
                    ForEach(GameTouchMode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                } label: {
                    Text("Game touch")
                        .font(.system(size: 19, weight: .bold))
                        .foregroundColor(.white)
                }
                .pickerStyle(.menu)
                .tint(Theme.secondaryText)
            }

            panel {
                menuRow(icon: "pencil.tip", title: "Edit controller", action: onEditController)
                RowDivider()
                menuRow(icon: "circle.grid.cross", title: "PS menu", action: onPSMenu)
                RowDivider()
                menuRow(icon: "move.3d", title: "Move button") {}
            }
        }
    }

    // MARK: - Image tab

    private var imageTab: some View {
        VStack(spacing: 16) {
            panel {
                menuValueRow(icon: "photo", title: "Resolution",
                             value: Binding(get: { settings.videoQuality.shortLabel },
                                            set: { _ in }))
            }

            panel {
                Picker(selection: $settings.imageProfile) {
                    ForEach(ImageProfile.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                } label: {
                    Text("Image")
                        .font(.system(size: 19, weight: .bold))
                        .foregroundColor(.white)
                }
                .pickerStyle(.menu)
                .tint(Theme.secondaryText)
                RowDivider().padding(.vertical, 6)
                GreenSlider(label: "Intensity", value: $settings.imageIntensity)
                GreenSlider(label: "Saturation", value: $settings.imageSaturation)
                GreenSlider(label: "Contrast", value: $settings.imageContrast)
                GreenSlider(label: "Brightness", value: $settings.imageBrightness, range: -50...50)
            }

            panel {
                ToggleRow(title: "FSR", isOn: $settings.fsrEnabled)
                RowDivider().padding(.vertical, 6)
                GreenSlider(label: "Sharpness", value: $settings.sharpness)
                RowDivider().padding(.vertical, 6)
                Picker(selection: $settings.fitMode) {
                    ForEach(["Original", "Fill", "Stretch"], id: \.self) { Text($0).tag($0) }
                } label: {
                    Text("Fit")
                        .font(.system(size: 19, weight: .bold))
                        .foregroundColor(.white)
                }
                .pickerStyle(.menu)
                .tint(Theme.secondaryText)
            }
        }
    }

    // MARK: - Audio tab

    private var audioTab: some View {
        VStack(spacing: 16) {
            panel {
                HStack(spacing: 12) {
                    Image(systemName: "speaker.wave.2.fill").foregroundColor(.white)
                    Slider(value: $settings.volume, in: 0...100)
                        .tint(Theme.accent)
                    Text("\(Int(settings.volume))%")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 56, alignment: .trailing)
                }
            }
            panel {
                ToggleRow(title: "Play with other apps", isOn: $settings.playWithOtherApps)
            }
            panel {
                GreenSlider(label: "Microphone", value: $settings.micVolume)
                RowDivider().padding(.vertical, 6)
                ToggleRow(title: "High-quality Bluetooth", isOn: $settings.highQualityBluetooth)
                RowDivider().padding(.vertical, 6)
                menuRow(icon: "sparkles", title: "Mic mode") {}
            }
            panel {
                ToggleRow(title: "Game sound in clip", isOn: $settings.gameSoundInClip)
                RowDivider().padding(.vertical, 6)
                ToggleRow(title: "Microphone in clip", isOn: $settings.micInClip)
                RowDivider().padding(.vertical, 6)
                ToggleRow(title: "Save screenshots to Photos", isOn: $settings.saveScreenshotsToPhotos)
            }
        }
    }

    // MARK: - Session tab

    private var sessionTab: some View {
        VStack(spacing: 16) {
            panel {
                VStack(alignment: .leading, spacing: 2) {
                    Text(playTimeText)
                        .font(.system(size: 40, weight: .heavy))
                        .foregroundColor(.white)
                    Text("Play time")
                        .font(.system(size: 16))
                        .foregroundColor(Theme.secondaryText)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                RowDivider().padding(.vertical, 8)
                HStack {
                    Text("Account")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundColor(.white)
                    Spacer()
                    Text("Unavailable")
                        .font(.system(size: 17))
                        .foregroundColor(Theme.secondaryText)
                }
            }

            panel {
                ToggleRow(title: "On-screen indicator", isOn: $settings.showOnScreenIndicator)
            }

            panel {
                HStack(alignment: .top) {
                    Text("Video")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 90, alignment: .leading)
                    Spacer()
                    Text(videoStatsText)
                        .font(.system(size: 15))
                        .foregroundColor(Theme.secondaryText)
                        .multilineTextAlignment(.trailing)
                }
                RowDivider().padding(.vertical, 8)
                HStack(alignment: .top) {
                    Text("Summary")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 90, alignment: .leading)
                    Spacer()
                    Text("Packets, decoder and connection health")
                        .font(.system(size: 15))
                        .foregroundColor(Theme.secondaryText)
                        .multilineTextAlignment(.trailing)
                }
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
        return "\(fps) FPS · \(mbps) Mb/s · 1920×1080"
    }

    // MARK: - Components

    private func actionCircle(icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(width: 58, height: 58)
                    .background(Circle().fill(Color.white.opacity(0.10)))
                Text(label)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(Theme.secondaryText)
                    .lineLimit(1)
            }
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
    }

    private func menuRow(icon: String, title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(width: 24)
                Text(title)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(.white)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(Theme.secondaryText)
            }
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func menuValueRow(icon: String, title: String, value: Binding<String>) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(.white)
                .frame(width: 24)
            Text(title)
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(.white)
            Spacer()
            Text(value.wrappedValue)
                .font(.system(size: 17))
                .foregroundColor(Theme.secondaryText)
            Image(systemName: "chevron.down")
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(Theme.secondaryText)
        }
    }

    private func panel<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18).fill(Color.white.opacity(0.06)))
    }

    private var quitButton: some View {
        Button(action: onQuit) {
            HStack(spacing: 10) {
                Image(systemName: "rectangle.portrait.and.arrow.right")
                    .font(.system(size: 17, weight: .bold))
                Text("Quit game")
                    .font(.system(size: 19, weight: .bold))
            }
            .foregroundColor(Theme.danger)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(
                RoundedRectangle(cornerRadius: 18)
                    .fill(Theme.danger.opacity(0.16))
            )
        }
        .buttonStyle(.plain)
    }
}
