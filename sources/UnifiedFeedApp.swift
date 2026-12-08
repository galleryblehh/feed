import SwiftUI
import AVFoundation

@main
struct UnifiedFeedApp: App {
    @StateObject private var store = AppStore()

    init() {
        // Play sound even when the silent switch is on.
        try? AVAudioSession.sharedInstance().setCategory(.playback)
        try? AVAudioSession.sharedInstance().setActive(true)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .preferredColorScheme(.dark)
        }
    }
}
