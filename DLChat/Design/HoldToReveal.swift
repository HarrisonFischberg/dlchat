import SwiftUI
import UIKit

/// Shows its content only while a finger is held on the button; letting go hides it again.
/// VoiceOver gets a Show / Hide action instead, since holding is a gesture.
struct HoldToReveal<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content
    @State private var held = false
    @State private var toggled = false

    private var shown: Bool { held || toggled }

    var body: some View {
        VStack(alignment: .leading, spacing: DLSpace.xs) {
            if shown { content }
            Text(shown ? "Let go to hide it" : title)
                .font(.dl(.title3, .bold)).foregroundStyle(Color.dlGo)
                .frame(maxWidth: .infinity, minHeight: DLSize.primary)
                .background(Color.dlPanel, in: RoundedRectangle.panel())
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { _ in if !held { held = true; UIImpactFeedbackGenerator(style: .light).impactOccurred() } }
                    .onEnded { _ in held = false })
                .accessibilityLabel(title)
                .accessibilityAddTraits(.isButton)
                .accessibilityIdentifier("hold-reveal")
                .accessibilityAction(named: toggled ? "Hide" : "Show") { toggled.toggle() }
        }
        .animation(.spring(duration: 0.2), value: shown)
        .onDisappear { held = false; toggled = false }
    }
}
