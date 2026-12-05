//  SettingsView.swift
//  Mg Play
//
//  Settings — every control here has a real effect.
//

import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var consoleStore: ConsoleStore
    @EnvironmentObject var settings: SettingsStore
    @EnvironmentObject var toast: ToastCenter

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.background.ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(settings.t(.settingsTitle))
                            .font(.system(size: 34, weight: .heavy, design: .rounded))
                            .foregroundColor(Theme.textPrimary)
                            .padding(.horizontal, 24)
                            .padding(.top, 16)

                        SectionTitle(text: settings.t(.general))
                        CardBox {
                            NavigationLink {
                                LanguageView(settings: settings)
                            } label: {
                                SettingRow(icon: "globe", title: settings.t(.language),
                                           value: languageLabel)
                            }
                            .buttonStyle(.plain)
                        }

                        SectionTitle(text: settings.t(.streaming))
                        CardBox {
                            NavigationLink {
                                QualityView(settings: settings)
                            } label: {
                                SettingRow(icon: "video", title: settings.t(.videoQuality),
                                           value: settings.videoQuality.shortLabel)
                            }
                            .buttonStyle(.plain)
                        }

                        SectionTitle(text: settings.t(.gamepadSection))
                        CardBox {
                            NavigationLink {
                                GamepadSettingsView(settings: settings)
                            } label: {
                                SettingRow(icon: "gamecontroller", title: settings.t(.gamepadSection))
                            }
                            .buttonStyle(.plain)
                            RowDivider()
                            ToggleRow(title: settings.t(.physicalController),
                                      subtitle: settings.t(.physicalControllerHint),
                                      isOn: $settings.physicalControllerEnabled)
                        }

                        SectionTitle(text: settings.t(.audioSection))
                        CardBox {
                            ToggleRow(title: settings.t(.playWithOtherApps),
                                      subtitle: settings.t(.playWithOtherAppsHint),
                                      isOn: $settings.playWithOtherApps)
                            RowDivider()
                            ToggleRow(title: settings.t(.hqBluetooth),
                                      isOn: $settings.highQualityBluetooth)
                        }

                        SectionTitle(text: settings.t(.accountSection))
                        CardBox {
                            NavigationLink {
                                AccountView(settings: settings, consoleStore: consoleStore, toast: toast)
                            } label: {
                                SettingRow(icon: "person.crop.circle", title: settings.t(.psnAccount),
                                           value: settings.psnOnlineId.isEmpty ? nil : settings.psnOnlineId)
                            }
                            .buttonStyle(.plain)
                        }

                        SectionTitle(text: settings.t(.about))
                        CardBox {
                            NavigationLink {
                                AboutView(settings: settings)
                            } label: {
                                SettingRow(icon: "info.circle", title: settings.t(.about),
                                           value: "1.3.0")
                            }
                            .buttonStyle(.plain)
                        }

                        Spacer(minLength: 130)
                    }
                }
            }
        }
        .accentColor(Theme.accent)
    }

    private var languageLabel: String {
        settings.language == "Automatic" ? settings.t(.languageAuto) : settings.language
    }
}

// MARK: - Language

struct LanguageView: View {
    @ObservedObject var settings: SettingsStore
    private let options = ["Automatic", "English", "Português"]

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            ScrollView {
                CardBox {
                    ForEach(options.indices, id: \.self) { index in
                        if index > 0 { RowDivider() }
                        let option = options[index]
                        Button {
                            Haptics.tap()
                            settings.language = option
                        } label: {
                            HStack {
                                Text(option == "Automatic" ? settings.t(.languageAuto) : option)
                                    .font(.system(size: 17, weight: .semibold))
                                    .foregroundColor(Theme.textPrimary)
                                Spacer()
                                if settings.language == option {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.system(size: 20))
                                        .foregroundColor(Theme.accent)
                                }
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 14)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.top, 18)
            }
        }
        .navigationTitle(settings.t(.language))
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Video quality

struct QualityView: View {
    @ObservedObject var settings: SettingsStore

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            ScrollView {
                CardBox {
                    ForEach(VideoQualityOption.allCases, id: \.self) { option in
                        Button {
                            Haptics.tap()
                            settings.videoQuality = option
                        } label: {
                            HStack {
                                Text(option.rawValue)
                                    .font(.system(size: 17, weight: .semibold))
                                    .foregroundColor(Theme.textPrimary)
                                Spacer()
                                if settings.videoQuality == option {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.system(size: 20))
                                        .foregroundColor(Theme.accent)
                                }
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 14)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        if option != VideoQualityOption.allCases.last {
                            RowDivider()
                        }
                    }
                }
                .padding(.top, 18)

                SectionTitle(text: settings.t(.videoQuality))
                CardBox {
                    Text(settings.t(.videoQualityHint))
                        .font(.system(size: 13.5))
                        .foregroundColor(Theme.textSecondary)
                        .padding(16)
                }
                Spacer(minLength: 60)
            }
        }
        .navigationTitle(settings.t(.videoQuality))
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Gamepad

struct GamepadSettingsView: View {
    @ObservedObject var settings: SettingsStore

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            ScrollView {
                CardBox {
                    VStack(spacing: 16) {
                        ValueSlider(label: settings.t(.opacity), value: $settings.gamepadOpacity, range: 20...100)
                        ValueSlider(label: settings.t(.size), value: $settings.gamepadScale, range: 70...130)
                        ToggleRow(title: settings.t(.haptics), isOn: Binding(
                            get: { settings.gamepadHapticsEnabled },
                            set: { settings.gamepadHapticsEnabled = $0; Haptics.enabled = $0 }
                        ))
                    }
                    .padding(16)
                }
                .padding(.top, 18)
                Spacer(minLength: 60)
            }
        }
        .navigationTitle(settings.t(.gamepadSection))
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Account

struct AccountView: View {
    @ObservedObject var settings: SettingsStore
    @ObservedObject var consoleStore: ConsoleStore
    let toast: ToastCenter

    @State private var accountId = ""
    @State private var onlineId = ""

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            ScrollView {
                CardBox {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(settings.t(.accountIdLabel))
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(Theme.textSecondary)
                        TextField("0123456789abcdef", text: $accountId)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .font(.system(size: 16, design: .monospaced))
                            .foregroundColor(.white)
                            .padding(12)
                            .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.07)))
                        Text(settings.t(.accountIdHint))
                            .font(.system(size: 12))
                            .foregroundColor(Theme.textSecondary)

                        Text(settings.t(.onlineIdLabel))
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(Theme.textSecondary)
                            .padding(.top, 10)
                        TextField("PSN ID", text: $onlineId)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .font(.system(size: 16))
                            .foregroundColor(.white)
                            .padding(12)
                            .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.07)))
                    }
                    .padding(16)
                }
                .padding(.top, 18)

                ActionButton(title: settings.t(.signOut), icon: "rectangle.portrait.and.arrow.right",
                             style: .danger) {
                    settings.psnAccountId = ""
                    settings.psnOnlineId = ""
                    accountId = ""
                    onlineId = ""
                    for console in consoleStore.consoles {
                        consoleStore.remove(console)
                    }
                    toast.show(settings.t(.signedOut))
                }
                .padding(.horizontal, 20)
                .padding(.top, 20)

                Spacer(minLength: 60)
            }
        }
        .navigationTitle(settings.t(.psnAccount))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            accountId = settings.psnAccountId
            onlineId = settings.psnOnlineId
        }
        .onChange(of: accountId) { settings.psnAccountId = $0 }
        .onChange(of: onlineId) { settings.psnOnlineId = $0 }
    }
}

// MARK: - About

struct AboutView: View {
    @ObservedObject var settings: SettingsStore

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 14) {
                    Image(systemName: "playstation.logo")
                        .font(.system(size: 52, weight: .medium))
                        .foregroundColor(Theme.accent)
                        .padding(.top, 36)
                    Text("Mg Play")
                        .font(.system(size: 26, weight: .heavy, design: .rounded))
                        .foregroundColor(Theme.textPrimary)
                    Text("\(settings.t(.version)) 1.3.0")
                        .font(.system(size: 15))
                        .foregroundColor(Theme.textSecondary)
                    Text(settings.t(.aboutText))
                        .font(.system(size: 14))
                        .foregroundColor(Theme.textSecondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 30)
                    Spacer(minLength: 60)
                }
            }
        }
        .navigationTitle(settings.t(.about))
        .navigationBarTitleDisplayMode(.inline)
    }
}
