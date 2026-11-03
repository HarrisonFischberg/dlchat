import SwiftUI

@main
struct DLChatApp: App {
    private let launch = Launch()

    var body: some Scene {
        WindowGroup {
            ConceptC(start: launch.screen)
        }
    }
}
