//  SettingsView.swift
//  MGPlay
//
//  Settings screen styled after the reference mockups.
//

import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var consoleStore: ConsoleStore
    @EnvironmentObject var settings: SettingsStore

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.background.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Settings")
                            .font(.system(size: 40, weight: .heavy))
                            .foregroundColor(.white)
                            .padding(.horizontal, 36)
                            .padding(.top, 12)

                        SectionHeader(title: "Preferences")

                        Card {
                            NavigationLink {
                                LanguageView(settings: settings)
                            } label: {
                                SettingsRow(icon: "globe", title: "Language",
                                            value: settings.language, showChevron: true)
                            }
                            .buttonStyle(.plain)
                            RowDivider()
                            NavigationLink {
                                RemotePlaySettingsView(settings: settings)
                            } label: {
                                SettingsRow(icon: "cloud", title: "xCloud", value: "On")
                            }
                            .buttonStyle(.plain)
                            RowDivider()
                            NavigationLink {
                                ConsolesSettingsView()
                                    .environmentObject(consoleStore)
                            } label: {
                                SettingsRow(icon: "desktopcomputer", title: "Consoles",
                                            value: "\(consoleStore.consoles.count)")
                            }
                            .buttonStyle(.plain)
                            RowDivider()
                            NavigationLink {
                                LibrarySettingsView()
                                    .environmentObject(consoleStore)
                            } label: {
                                SettingsRow(icon: "arrow.triangle.2.circlepath", title: "Refresh library",
                                            subtitle: "\(consoleStore.consoles.count) consoles")
                            }
                            .buttonStyle(.plain)
                        }

                        SectionHeader(title: "Experience")

                        Card {
                            NavigationLink {
                                VirtualGamepadSettingsView(settings: settings)
                            } label: {
                                SettingsRow(icon: "gamecontroller", title: "Virtual Gamepad")
                            }
                            .buttonStyle(.plain)
                            RowDivider()
                            NavigationLink {
                                PhysicalControllerView(settings: settings)
                            } label: {
                                SettingsRow(icon: "slider.horizontal.3", title: "Physical controller")
                            }
                            .buttonStyle(.plain)
                        }

                        SectionHeader(title: "Display")

                        Card {
                            NavigationLink {
                                VideoQualityView(settings: settings)
                            } label: {
                                SettingsRow(icon: "photo.on.rectangle.angled", title: "Video quality",
                                            value: settings.videoQuality.shortLabel)
                            }
                            .buttonStyle(.plain)
                        }

                        SectionHeader(title: "Account")

                        Card {
                            Button {
                                settings.psnAccountId = ""
                                settings.psnOnlineId = ""
                            } label: {
                                SettingsRow(icon: "rectangle.portrait.and.arrow.right",
                                            title: "Sign out",
                                            iconTint: Theme.danger,
                                            iconBackground: Theme.danger.opacity(0.18),
                                            titleColor: Theme.danger)
                            }
                            .buttonStyle(.plain)
                            RowDivider()
                            NavigationLink {
                                AboutView()
                            } label: {
                                SettingsRow(icon: "info.circle", title: "About XTOYBOX",
                                            value: "1.2.4")
                            }
                            .buttonStyle(.plain)
                        }

                        Spacer(minLength: 130)
                    }
                }
            }
            .navigationBarHidden(true)
        }
        .accentColor(Theme.accent)
    }
}

// MARK: - Sub screens

struct LanguageView: View {
    @ObservedObject var settings: SettingsStore
    private let options = ["Automatic", "English", "Português", "Español", "日本語"]

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            ScrollView {
                Card {
                    ForEach(options.indices, id: \.self) { index in
                        if index > 0 { RowDivider() }
                        let option = options[index]
                        Button {
                            settings.language = option
                        } label: {
                            HStack {
                                Text(option)
                                    .font(.system(size: 19, weight: .bold))
                                    .foregroundColor(.white)
                                Spacer()
                                if settings.language == option {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 17, weight: .bold))
                                        .foregroundColor(Theme.accent)
                                }
                            }
                            .padding(.horizontal, 18)
                            .padding(.vertical, 15)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.top, 20)
            }
        }
        .navigationTitle("Language")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct RemotePlaySettingsView: View {
    @ObservedObject var settings: SettingsStore

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 0) {
                    SectionHeader(title: "Connection")
                    Card {
                        VStack(spacing: 16) {
                            ToggleRow(title: "Play with other apps", isOn: $settings.playWithOtherApps)
                            RowDivider()
                            ToggleRow(title: "High-quality Bluetooth", isOn: $settings.highQualityBluetooth)
                        }
                        .padding(18)
                    }
                    SectionHeader(title: "Touch")
                    Card {
                        VStack(spacing: 6) {
                            Picker(selection: $settings.gameTouch) {
                                ForEach(GameTouchMode.allCases, id: \.self) { mode in
                                    Text(mode.rawValue).tag(mode)
                                }
                            } label: {
                                Text("Game touch")
                                    .font(.system(size: 19, weight: .bold))
                                    .foregroundColor(.white)
                            }
                            .pickerStyle(.menu)
                            .tint(Theme.secondaryText)
                        }
                        .padding(18)
                    }
                    Spacer(minLength: 60)
                }
            }
        }
        .navigationTitle("Remote Play")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct ConsolesSettingsView: View {
    @EnvironmentObject var consoleStore: ConsoleStore

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            ScrollView {
                Card {
                    if consoleStore.consoles.isEmpty {
                        Text("No paired consoles")
                            .font(.system(size: 17))
                            .foregroundColor(Theme.secondaryText)
                            .padding(24)
                    } else {
                        ForEach(consoleStore.consoles.indices, id: \.self) { index in
                            if index > 0 { RowDivider() }
                            let console = consoleStore.consoles[index]
                            SettingsRow(icon: "playstation.logo", title: console.nickname,
                                        subtitle: console.host, showChevron: false)
                                .contextMenu {
                                    Button(role: .destructive) {
                                        consoleStore.remove(console)
                                    } label: {
                                        Label("Remove", systemImage: "trash")
                                    }
                                }
                        }
                    }
                }
                .padding(.top, 20)
            }
        }
        .navigationTitle("Consoles")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct LibrarySettingsView: View {
    @EnvironmentObject var consoleStore: ConsoleStore
    @State private var refreshing = false

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 0) {
                    SectionHeader(title: "Library")
                    Card {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("\(consoleStore.consoles.count) paired consoles")
                                .font(.system(size: 19, weight: .bold))
                                .foregroundColor(.white)
                            Text("Consoles are discovered over your local network. Refresh to re-detect their current IP addresses.")
                                .font(.system(size: 15))
                                .foregroundColor(Theme.secondaryText)
                            Button {
                                refreshing = true
                                DispatchQueue.global(qos: .userInitiated).async {
                                    let found = PSDiscovery.discover(durationMs: 2500)
                                    DispatchQueue.main.async {
                                        for console in consoleStore.consoles {
                                            if let match = found.first(where: { $0.id == console.id || $0.host == console.host }) {
                                                consoleStore.updateHost(id: console.id, host: match.host)
                                            }
                                        }
                                        refreshing = false
                                    }
                                }
                            } label: {
                                Label(refreshing ? "Refreshing…" : "Refresh now", systemImage: "arrow.clockwise")
                                    .font(.system(size: 17, weight: .bold))
                                    .foregroundColor(Theme.accent)
                            }
                            .buttonStyle(.plain)
                            .disabled(refreshing)
                        }
                        .padding(18)
                    }
                    Spacer(minLength: 60)
                }
            }
        }
        .navigationTitle("Refresh library")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct VirtualGamepadSettingsView: View {
    @ObservedObject var settings: SettingsStore

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 0) {
                    SectionHeader(title: "Opacity")
                    Card {
                        VStack(spacing: 18) {
                            GreenSlider(label: "Buttons", value: $settings.gamepadOpacity, range: 20...100)
                            RowDivider()
                            GreenSlider(label: "Size", value: $settings.gamepadScale, range: 70...130)
                            RowDivider()
                            ToggleRow(title: "Haptics", isOn: $settings.gamepadHapticsEnabled)
                        }
                        .padding(18)
                    }
                    SectionHeader(title: "Info")
                    Card {
                        Text("Opacity and size apply to the on-screen controls during a session. Open the in-game menu (top-right button while playing) to fine-tune positions.")
                            .font(.system(size: 15))
                            .foregroundColor(Theme.secondaryText)
                            .padding(18)
                    }
                    Spacer(minLength: 60)
                }
            }
        }
        .navigationTitle("Virtual Gamepad")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct PhysicalControllerView: View {
    @ObservedObject var settings: SettingsStore

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 0) {
                    SectionHeader(title: "Controller")
                    Card {
                        VStack(spacing: 16) {
                            ToggleRow(title: "Enable physical controllers", isOn: $settings.physicalControllerEnabled)
                            RowDivider()
                            SettingsRow(icon: "gamecontroller.fill", title: "DualShock 4 / DualSense",
                                        subtitle: "Connect via Bluetooth in iOS Settings", showChevron: false)
                        }
                        .padding(18)
                    }
                    SectionHeader(title: "Info")
                    Card {
                        Text("MFi, DualShock 4 and DualSense controllers are supported through the iOS Game Controller framework. The virtual gamepad stays available at the same time.")
                            .font(.system(size: 15))
                            .foregroundColor(Theme.secondaryText)
                            .padding(18)
                    }
                    Spacer(minLength: 60)
                }
            }
        }
        .navigationTitle("Physical controller")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct VideoQualityView: View {
    @ObservedObject var settings: SettingsStore

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            ScrollView {
                Card {
                    ForEach(VideoQualityOption.allCases, id: \.self) { option in
                        Button {
                            settings.videoQuality = option
                        } label: {
                            HStack {
                                Text(option.rawValue)
                                    .font(.system(size: 19, weight: .bold))
                                    .foregroundColor(.white)
                                Spacer()
                                if settings.videoQuality == option {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 17, weight: .bold))
                                        .foregroundColor(Theme.accent)
                                }
                            }
                            .padding(.horizontal, 18)
                            .padding(.vertical, 15)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.top, 20)

                SectionHeader(title: "Note")
                Card {
                    Text("The regular PS4 maxes out at 720p for Remote Play. Select 1080p for PS4 Pro. Changes apply on the next connection.")
                        .font(.system(size: 15))
                        .foregroundColor(Theme.secondaryText)
                        .padding(18)
                }
                Spacer(minLength: 60)
            }
        }
        .navigationTitle("Video quality")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct AboutView: View {
    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 18) {
                    Image(systemName: "playstation.logo")
                        .font(.system(size: 60, weight: .medium))
                        .foregroundColor(.white)
                        .padding(.top, 40)
                    Text("XTOYBOX")
                        .font(.system(size: 28, weight: .heavy))
                        .foregroundColor(.white)
                    Text("Version 1.2.4")
                        .font(.system(size: 16))
                        .foregroundColor(Theme.secondaryText)
                    Text("An open-source Remote Play client for PS4, inspired by PS Remote Play and Chiaki. Stream the screen and sound of your console to your iPhone with a fully customizable virtual gamepad.")
                        .font(.system(size: 15))
                        .foregroundColor(Theme.secondaryText)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)
                    Spacer(minLength: 60)
                }
            }
        }
        .navigationTitle("About")
        .navigationBarTitleDisplayMode(.inline)
    }
}
