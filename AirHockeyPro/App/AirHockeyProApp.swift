import SwiftUI

@main
struct AirHockeyProApp: App {
    init() {
        FontRegistry.registerBundledFonts()
        SoundPlayer.shared.prepare()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
