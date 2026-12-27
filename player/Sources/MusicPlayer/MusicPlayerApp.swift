import SwiftUI

@main
struct MusicPlayerApp: App {
    var body: some Scene {
        WindowGroup("MusicPlayer") {
            RootView()
                .frame(minWidth: 1000, minHeight: 640)
        }
    }
}
