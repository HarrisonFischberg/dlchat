import SwiftUI

@main
struct DLChatApp: App {
    private let launch = Launch()

    var body: some Scene {
        WindowGroup {
            switch launch.concept {
            case "A": ConceptA(start: launch.screen)
            case "B": ConceptB(start: launch.screen)
            case "C": ConceptC(start: launch.screen)
            default: ConceptPicker()
            }
        }
    }
}

/// Design-phase only: flip between the three directions on the simulator.
struct ConceptPicker: View {
    var body: some View {
        NavigationStack {
            List {
                NavigationLink("A  Night Watch") { ConceptA(start: nil) }
                NavigationLink("B  Logbook") { ConceptB(start: nil) }
                NavigationLink("C  Console") { ConceptC(start: nil) }
            }
            .navigationTitle("DLChat concepts")
        }
    }
}
