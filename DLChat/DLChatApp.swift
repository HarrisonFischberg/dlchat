import SwiftUI

@main
struct DLChatApp: App {
    private let launch = Launch()

    var body: some Scene {
        WindowGroup {
            RootView(start: launch.screen)
        }
    }
}
