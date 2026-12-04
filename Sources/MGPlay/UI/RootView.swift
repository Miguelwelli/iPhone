//  RootView.swift
//  MGPlay
//
//  Floating pill tab bar (Home / Games / Settings) like the reference.
//

import SwiftUI

enum AppTab: Int {
    case home, games, settings
}

struct RootView: View {
    @State private var tab: AppTab = .home

    var body: some View {
        ZStack(alignment: .bottom) {
            Theme.background.ignoresSafeArea()

            Group {
                switch tab {
                case .home: HomeView()
                case .games: GamesView()
                case .settings: SettingsView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            FloatingTabBar(tab: $tab)
                .padding(.bottom, 10)
        }
        .preferredColorScheme(.dark)
    }
}

struct FloatingTabBar: View {
    @Binding var tab: AppTab

    var body: some View {
        HStack(spacing: 0) {
            tabButton(.home, icon: "house.fill", label: "Home")
            tabButton(.games, icon: "gamecontroller.fill", label: "Games")
            tabButton(.settings, icon: "gearshape.fill", label: "Settings")
        }
        .padding(10)
        .background(
            Capsule()
                .fill(Color(red: 0.13, green: 0.13, blue: 0.14))
                .overlay(
                    Capsule().stroke(Color.white.opacity(0.08), lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.5), radius: 16, y: 8)
        )
        .frame(maxWidth: 420)
    }

    private func tabButton(_ target: AppTab, icon: String, label: String) -> some View {
        Button {
            withAnimation(.easeInOut(duration: 0.15)) { tab = target }
        } label: {
            VStack(spacing: 3) {
                Image(systemName: icon)
                    .font(.system(size: 22, weight: .semibold))
                Text(label)
                    .font(.system(size: 13, weight: .bold))
            }
            .foregroundColor(tab == target ? .white : Theme.secondaryText)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(
                ZStack {
                    if tab == target {
                        Circle()
                            .fill(Theme.accent.opacity(0.28))
                            .frame(width: 62, height: 62)
                            .blur(radius: 2)
                    }
                }
            )
        }
        .buttonStyle(.plain)
    }
}
