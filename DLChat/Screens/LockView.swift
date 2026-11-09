import SwiftUI
import UIKit

/// Shown over everything while a PIN is set and the app is locked. A normal PIN and the duress PIN
/// both end in the same unlock; nothing here says which one was typed.
struct LockView: View {
    let lock: AppLock
    let wipe: () -> Bool
    @State private var digits = ""
    @State private var note = ""
    @State private var waitUntil: Date?
    private let rows = [["1", "2", "3"], ["4", "5", "6"], ["7", "8", "9"]]

    var body: some View {
        ZStack {
            Color.dlNight.ignoresSafeArea()
            ScrollView {
                VStack(spacing: DLSpace.md) {
                    Text("Enter your PIN").font(.dl(.title2, .semibold)).foregroundStyle(Color.dlText)
                        .padding(.top, DLSpace.lg)
                    Text(digits.isEmpty ? "No digits yet" : String(repeating: "• ", count: digits.count))
                        .font(.dl(.title, .bold)).foregroundStyle(digits.isEmpty ? Color.dlSoft : Color.dlText)
                        .frame(minHeight: DLSize.control)
                        .accessibilityLabel("\(digits.count) digits entered")
                        .accessibilityIdentifier("lock-digits")
                    Text(note).font(.dl(.subheadline)).foregroundStyle(Color.dlWarn)
                        .frame(maxWidth: .infinity, minHeight: 20).multilineTextAlignment(.center)
                        .accessibilityIdentifier("lock-note")
                    VStack(spacing: DLSpace.sm) {
                        ForEach(rows, id: \.self) { row in
                            HStack(spacing: DLSpace.sm) { ForEach(row, id: \.self) { key($0) } }
                        }
                        HStack(spacing: DLSpace.sm) {
                            Color.clear.frame(maxWidth: .infinity, minHeight: 64)
                            key("0")
                            Button { Haptics.tap(); if !digits.isEmpty { digits.removeLast() } } label: {
                                Image(systemName: "delete.left").font(.dl(.title2, .bold)).foregroundStyle(Color.dlText)
                                    .frame(maxWidth: .infinity, minHeight: 64)
                                    .background(Color.dlPanel, in: RoundedRectangle.panel())
                            }
                            .accessibilityLabel("Delete last digit")
                        }
                    }
                    Button("Unlock", action: submit).buttonStyle(.dlPrimary)
                        .disabled(digits.isEmpty).accessibilityIdentifier("lock-unlock")
                    // Someone may only ever see this screen, so wiping must be possible from here.
                    HoldToWipeButton(onWipe: wipe).padding(.top, DLSpace.md)
                }
                .padding(.horizontal, DLSpace.md)
            }
        }
    }

    private func key(_ digit: String) -> some View {
        Button { Haptics.tap(); if digits.count < 32 { digits.append(digit) } } label: {
            Text(digit).font(.dl(.title, .bold)).foregroundStyle(Color.dlText)
                .frame(maxWidth: .infinity, minHeight: 64)
                .background(Color.dlPanel, in: RoundedRectangle.panel())
        }
        .accessibilityLabel(digit)
    }

    private func submit() {
        let result = lock.enter(digits)
        digits = ""
        switch result {
        case .unlocked:
            note = ""
        case .wrong:
            note = "Wrong PIN."
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        case .wipeFailed:
            note = "Could not finish. Try again."
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        case .waiting(let seconds):
            note = "Too many wrong tries. Wait \(Self.format(seconds)) and try again."
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        }
    }

    private static func format(_ seconds: Int) -> String {
        seconds >= 120 ? "\((seconds + 59) / 60) minutes" : "\(seconds) seconds"
    }
}
