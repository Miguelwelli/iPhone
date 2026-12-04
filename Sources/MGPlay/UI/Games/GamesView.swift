//  GamesView.swift
//  MGPlay
//
//  Quick shortcuts: launch a session straight into the console.
//

import SwiftUI

struct GamesView: View {
    @EnvironmentObject var consoleStore: ConsoleStore
    @EnvironmentObject var settings: SettingsStore
    @State private var activeSession: PairedConsole?

    private struct Tile {
        let title: String
        let symbol: String
        let tint: Color
    }

    private let sampleTiles: [Tile] = [
        Tile(title: "Remote Play", symbol: "play.tv.fill", tint: Color(red: 0.25, green: 0.45, blue: 0.95)),
        Tile(title: "Share Play", symbol: "person.2.fill", tint: Color(red: 0.85, green: 0.35, blue: 0.55)),
    ]

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Games")
                        .font(.system(size: 40, weight: .heavy))
                        .foregroundColor(.white)
                        .padding(.horizontal, 36)
                        .padding(.top, 12)

                    SectionHeader(title: "Play")

                    if consoleStore.consoles.isEmpty {
                        Card {
                            VStack(spacing: 10) {
                                Text("Pair a console first")
                                    .font(.system(size: 19, weight: .bold))
                                    .foregroundColor(.white)
                                Text("Your paired PS4 will appear here.")
                                    .font(.system(size: 15))
                                    .foregroundColor(Theme.secondaryText)
                            }
                            .padding(24)
                        }
                    } else {
                        Card {
                            ForEach(consoleStore.consoles.indices, id: \.self) { index in
                                if index > 0 { RowDivider() }
                                let console = consoleStore.consoles[index]
                                Button {
                                    activeSession = console
                                } label: {
                                    HStack(spacing: 16) {
                                        IconBadge(systemName: "gamecontroller.fill")
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text("Play on \(console.nickname)")
                                                .font(.system(size: 20, weight: .bold))
                                                .foregroundColor(.white)
                                            Text("Start streaming now")
                                                .font(.system(size: 14, weight: .medium))
                                                .foregroundColor(Theme.secondaryText)
                                        }
                                        Spacer()
                                        Image(systemName: "chevron.right")
                                            .foregroundColor(Theme.secondaryText)
                                    }
                                    .padding(.horizontal, 18)
                                    .padding(.vertical, 14)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    SectionHeader(title: "Shortcuts")
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible())], spacing: 14) {
                        ForEach(sampleTiles, id: \.title) { tile in
                            VStack(alignment: .leading, spacing: 12) {
                                Image(systemName: tile.symbol)
                                    .font(.system(size: 26, weight: .semibold))
                                    .foregroundColor(.white)
                                    .frame(width: 52, height: 52)
                                    .background(RoundedRectangle(cornerRadius: 14).fill(tile.tint.opacity(0.85)))
                                Text(tile.title)
                                    .font(.system(size: 17, weight: .bold))
                                    .foregroundColor(.white)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(16)
                            .background(
                                RoundedRectangle(cornerRadius: 20, style: .continuous)
                                    .fill(Theme.card)
                                    .overlay(RoundedRectangle(cornerRadius: 20).stroke(Theme.cardStroke, lineWidth: 1))
                            )
                        }
                    }
                    .padding(.horizontal, 20)

                    Spacer(minLength: 130)
                }
            }
        }
        .fullScreenCover(item: $activeSession) { console in
            StreamSessionView(console: console)
                .environmentObject(settings)
        }
    }
}
