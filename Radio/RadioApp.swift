import SwiftUI

@main
struct RadioApp: App {
    init() {
        // Start the player early so lock-screen and CarPlay controls are ready.
        _ = RadioPlayer.shared
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
