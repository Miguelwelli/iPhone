//  MGPlayApp.swift
//  Mg Play
//
//  App entry point.
//

import SwiftUI
import AVFoundation

@main
struct MGPlayApp: App {
    @StateObject private var consoleStore = ConsoleStore()
    @StateObject private var settings = SettingsStore()
    @StateObject private var toast = ToastCenter()

    init() {
        // Configure audio after the first frame renders: activating the audio
        // session during App.init can stall some iOS versions.
        DispatchQueue.main.async {
            try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try? AVAudioSession.sharedInstance().setActive(true)
            Haptics.enabled = true
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(consoleStore)
                .environmentObject(settings)
                .environmentObject(toast)
                .preferredColorScheme(.dark)
                .onAppear {
                    Haptics.enabled = settings.gamepadHapticsEnabled
                }
        }
    }
}
