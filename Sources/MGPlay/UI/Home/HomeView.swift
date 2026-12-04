//  HomeView.swift
//  MGPlay
//
//  Console list + connection entry point.
//

import SwiftUI

struct HomeView: View {
    @EnvironmentObject var consoleStore: ConsoleStore
    @EnvironmentObject var settings: SettingsStore
    @State private var showPair = false
    @State private var activeSession: PairedConsole?
    @State private var showSession = false

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text("MG Play")
                        .font(.system(size: 40, weight: .heavy))
                        .foregroundColor(.white)
                        .padding(.horizontal, 36)
                        .padding(.top, 12)

                    Text("Remote Play for your PS4")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(Theme.secondaryText)
                        .padding(.horizontal, 36)
                        .padding(.top, 2)

                    SectionHeader(title: "Consoles")

                    if consoleStore.consoles.isEmpty {
                        Card {
                            VStack(spacing: 12) {
                                Image(systemName: "playstation.logo")
                                    .font(.system(size: 34, weight: .medium))
                                    .foregroundColor(Theme.secondaryText)
                                    .symbolRenderingMode(.hierarchical)
                                Text("No console paired yet")
                                    .font(.system(size: 19, weight: .bold))
                                    .foregroundColor(.white)
                                Text("Pair your PS4 to stream its screen and sound to this iPhone.")
                                    .font(.system(size: 15))
                                    .foregroundColor(Theme.secondaryText)
                                    .multilineTextAlignment(.center)
                                Button {
                                    showPair = true
                                } label: {
                                    Label("Pair PS4", systemImage: "plus.circle.fill")
                                        .font(.system(size: 17, weight: .bold))
                                        .padding(.horizontal, 22)
                                        .padding(.vertical, 12)
                                        .background(Capsule().fill(Theme.accent.opacity(0.22)))
                                        .foregroundColor(Theme.accent)
                                }
                                .buttonStyle(.plain)
                                .padding(.top, 4)
                            }
                            .padding(.vertical, 30)
                            .padding(.horizontal, 20)
                        }
                    } else {
                        Card {
                            ForEach(Array(consoleStore.consoles.enumerated()), id: \.element.id) { index, console in
                                if index > 0 { RowDivider() }
                                consoleRow(console)
                            }
                        }

                        Button {
                            showPair = true
                        } label: {
                            Label("Pair another console", systemImage: "plus.circle.fill")
                                .font(.system(size: 17, weight: .bold))
                                .foregroundColor(Theme.accent)
                                .padding(.horizontal, 36)
                                .padding(.top, 18)
                        }
                        .buttonStyle(.plain)
                    }

                    SectionHeader(title: "How it works")
                    Card {
                        VStack(alignment: .leading, spacing: 14) {
                            infoRow(icon: "1.circle.fill", text: "On your PS4: Settings › Remote Play Connection Settings › Add Device")
                            infoRow(icon: "2.circle.fill", text: "Tap Pair PS4 and enter the 8-digit code shown on screen")
                            infoRow(icon: "3.circle.fill", text: "Tap your console to start streaming")
                        }
                        .padding(18)
                    }

                    Spacer(minLength: 130)
                }
            }
        }
        .sheet(isPresented: $showPair) {
            PairConsoleView()
        }
        .fullScreenCover(item: $activeSession) { console in
            StreamSessionView(console: console)
                .environmentObject(settings)
        }
    }

    private func consoleRow(_ console: PairedConsole) -> some View {
        Button {
            activeSession = console
        } label: {
            HStack(spacing: 16) {
                IconBadge(systemName: "playstation.logo")
                VStack(alignment: .leading, spacing: 2) {
                    Text(console.nickname)
                        .font(.system(size: 21, weight: .bold))
                        .foregroundColor(.white)
                    Text(console.host)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(Theme.secondaryText)
                }
                Spacer()
                Image(systemName: "play.fill")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(Theme.accent)
                    .frame(width: 42, height: 42)
                    .background(Circle().fill(Theme.accent.opacity(0.18)))
                Image(systemName: "chevron.right")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(Theme.secondaryText)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func infoRow(icon: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 20, weight: .semibold))
                .foregroundColor(Theme.accent)
            Text(text)
                .font(.system(size: 15))
                .foregroundColor(Theme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// Make PairedConsole usable in fullScreenCover(item:)
extension PairedConsole {
    var asItem: PairedConsole { self }
}
