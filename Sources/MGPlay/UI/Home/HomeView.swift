//  HomeView.swift
//  Mg Play
//
//  Console list and connection entry point.
//

import SwiftUI

struct HomeView: View {
    @EnvironmentObject var consoleStore: ConsoleStore
    @EnvironmentObject var settings: SettingsStore
    @EnvironmentObject var toast: ToastCenter
    @State private var showPair = false
    @State private var activeSession: PairedConsole?

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header

                    SectionTitle(text: settings.t(.pairedConsoles))

                    if consoleStore.consoles.isEmpty {
                        CardBox {
                            VStack(spacing: 12) {
                                Image(systemName: "playstation.logo")
                                    .font(.system(size: 30, weight: .medium))
                                    .foregroundColor(Theme.textSecondary)
                                Text(settings.t(.noConsoles))
                                    .font(.system(size: 18, weight: .bold))
                                    .foregroundColor(Theme.textPrimary)
                                Text(settings.t(.noConsolesHint))
                                    .font(.system(size: 14))
                                    .foregroundColor(Theme.textSecondary)
                                    .multilineTextAlignment(.center)
                            }
                            .padding(.vertical, 28)
                            .padding(.horizontal, 20)
                        }
                    } else {
                        CardBox {
                            ForEach(consoleStore.consoles.indices, id: \.self) { index in
                                if index > 0 { RowDivider() }
                                consoleRow(consoleStore.consoles[index])
                            }
                        }
                    }

                    ActionButton(title: consoleStore.consoles.isEmpty
                                 ? settings.t(.pairConsole)
                                 : settings.t(.pairAnother),
                                 icon: "plus.circle.fill") {
                        showPair = true
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 18)

                    SectionTitle(text: settings.t(.howItWorks))
                    CardBox {
                        VStack(alignment: .leading, spacing: 14) {
                            helpRow(number: "1", text: settings.t(.step1))
                            helpRow(number: "2", text: settings.t(.step2))
                            helpRow(number: "3", text: settings.t(.step3))
                        }
                        .padding(18)
                    }

                    Spacer(minLength: 130)
                }
            }
        }
        .sheet(isPresented: $showPair) {
            PairFlowView()
                .environmentObject(consoleStore)
                .environmentObject(settings)
                .environmentObject(toast)
        }
        .fullScreenCover(item: $activeSession) { console in
            StreamSessionView(console: console)
                .environmentObject(settings)
                .environmentObject(toast)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                Image(systemName: "playstation.logo")
                    .font(.system(size: 26, weight: .medium))
                    .foregroundColor(Theme.accent)
                Text("Mg Play")
                    .font(.system(size: 34, weight: .heavy, design: .rounded))
                    .foregroundColor(Theme.textPrimary)
            }
            Text(settings.t(.appTagline))
                .font(.system(size: 15, weight: .medium))
                .foregroundColor(Theme.textSecondary)
        }
        .padding(.horizontal, 24)
        .padding(.top, 16)
    }

    private func consoleRow(_ console: PairedConsole) -> some View {
        Button {
            Haptics.tap()
            activeSession = console
        } label: {
            SettingRow(icon: "playstation.logo",
                       title: console.nickname,
                       subtitle: console.host,
                       value: settings.t(.connect))
        }
        .buttonStyle(.plain)
    }

    private func helpRow(number: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(number)
                .font(.system(size: 13, weight: .heavy))
                .foregroundColor(.white)
                .frame(width: 26, height: 26)
                .background(Circle().fill(Theme.accent))
            Text(text)
                .font(.system(size: 14))
                .foregroundColor(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
