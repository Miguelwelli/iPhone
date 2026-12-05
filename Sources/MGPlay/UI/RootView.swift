//  RootView.swift
//  Mg Play
//
//  Two-tab shell: Home and Settings, with a floating tab bar and toast host.
//

import SwiftUI

enum AppTab: Int {
    case home, settings
}

struct RootView: View {
    @EnvironmentObject var settings: SettingsStore
    @EnvironmentObject var toast: ToastCenter
    @State private var tab: AppTab = .home

    var body: some View {
        ZStack(alignment: .bottom) {
            Theme.background.ignoresSafeArea()

            Group {
                switch tab {
                case .home: HomeView()
                case .settings: SettingsView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if let message = toast.message {
                VStack {
                    Spacer()
                    ToastView(text: message)
                }
                .transition(.opacity)
                .allowsHitTesting(false)
            }

            TabBar(tab: $tab)
                .padding(.horizontal, 40)
                .padding(.bottom, 8)
        }
        .preferredColorScheme(.dark)
    }
}

private struct TabBar: View {
    @EnvironmentObject var settings: SettingsStore
    @Binding var tab: AppTab

    var body: some View {
        HStack(spacing: 0) {
            tabButton(.home, icon: "house.fill", label: settings.t(.tabHome))
            tabButton(.settings, icon: "gearshape.fill", label: settings.t(.tabSettings))
        }
        .padding(6)
        .background(
            Capsule()
                .fill(Color(red: 0.13, green: 0.13, blue: 0.17))
                .overlay(Capsule().stroke(Color.white.opacity(0.08), lineWidth: 1))
                .shadow(color: .black.opacity(0.5), radius: 16, y: 8)
        )
    }

    private func tabButton(_ target: AppTab, icon: String, label: String) -> some View {
        Button {
            Haptics.tap()
            withAnimation(.easeInOut(duration: 0.15)) { tab = target }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 17, weight: .semibold))
                Text(label)
                    .font(.system(size: 15, weight: .bold))
            }
            .foregroundColor(tab == target ? .white : Theme.textSecondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 11)
            .background(
                Capsule().fill(tab == target ? Theme.accent : Color.clear)
            )
        }
        .buttonStyle(.plain)
    }
}
