import SwiftUI

@main
struct DLChatApp: App {
    @UIApplicationDelegateAdaptor(HygieneAppDelegate.self) private var appDelegate
    private let launch = Launch()

    var body: some Scene {
        WindowGroup {
            RootView(start: launch.screen)
        }
    }
}
