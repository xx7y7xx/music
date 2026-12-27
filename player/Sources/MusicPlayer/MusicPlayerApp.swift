import SwiftUI

@main
struct MusicPlayerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup("MusicPlayer") {
            RootView()
                .frame(minWidth: 1000, minHeight: 640)
        }
    }
}
