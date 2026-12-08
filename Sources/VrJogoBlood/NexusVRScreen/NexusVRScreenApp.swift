import SwiftUI

@main
struct NexusVRScreenApp: App {
    @StateObject private var capabilities = DeviceCapabilities()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(capabilities)
                .preferredColorScheme(.dark)
                .tint(NexusTheme.red)
        }
    }
}

enum NexusTheme {
    static let background = Color(red: 0.025, green: 0.027, blue: 0.035)
    static let panel = Color(red: 0.075, green: 0.078, blue: 0.09)
    static let red = Color(red: 0.88, green: 0.12, blue: 0.13)
    static let muted = Color.white.opacity(0.56)
}
