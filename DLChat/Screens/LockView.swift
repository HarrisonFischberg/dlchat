import SwiftUI
import UIKit

/// Shown over everything while the app is locked, or while it has no PIN yet (then it asks for a new
/// one, typed twice, and cannot be skipped). A normal PIN and the duress PIN both end in the same unlock;
/// nothing here says which one was typed.
struct LockView: View {
    let lock: AppLock
    let wipe: () -> Bool
    @State private var digits = ""
    @State private var note = ""
    /// Create mode: the first entry, waiting to be typed again.
    @State private var firstEntry: String?
    /// Create mode: the PIN length the person picked.
    @State private var length = AppLock.defaultLength
    /// "Face ID" or "Touch ID", read once when the screen appears.
    @State private var biometryName = "Face ID"

    private var creating: Bool { lock.mustCreatePIN && !lock.isLocked }

    private var title: String {
        guard creating else { return "Enter your PIN" }
        return firstEntry == nil ? "Create a PIN" : "Type it again"
    }
    private let rows = [["1", "2", "3"], ["4", "5", "6"], ["7", "8", "9"]]

    var body: some View {
        ZStack {
            Color.dlNight.ignoresSafeArea()
            ScrollView {
                VStack(spacing: DLSpace.md) {
                    Text(title).font(.dl(.title2, .semibold)).foregroundStyle(Color.dlText)
                        .padding(.top, DLSpace.lg)
                        .accessibilityIdentifier("lock-title")
                    if creating && firstEntry == nil {
                        Text("DLChat asks for this PIN every time you open it. A forgotten PIN cannot be recovered: the only way back in is to wipe everything.")
                            .font(.dl(.subheadline)).foregroundStyle(Color.dlSoft).multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                        DLSegments(selection: $length, options: AppLock.allowedLengths) { "\($0) digits" }
                        .accessibilityIdentifier("lock-length")
                        .onChange(of: length) { _, _ in digits = ""; note = "" }
                        if length == 4 {
                            Text("4 digits is quicker to type but easier to guess.")
                                .font(.dl(.footnote)).foregroundStyle(Color.dlSoft).multilineTextAlignment(.center)
                        }
                    }
                    Text(digits.isEmpty ? "No digits yet" : String(repeating: "• ", count: digits.count))
                        .font(digits.isEmpty ? .dlMono(.headline) : .dlMono(.title, .bold)).foregroundStyle(digits.isEmpty ? Color.dlSoft : Color.dlText)
                        // The readout window, as on Send: what has been keyed in so far.
                        .frame(maxWidth: .infinity, minHeight: 56)
                        .background(Color.dlWell, in: RoundedRectangle.key)
                        .overlay { RoundedRectangle.key.stroke(Color.dlEdge, lineWidth: DLStroke.hair) }
                        .accessibilityLabel("\(digits.count) digits entered")
                        .accessibilityIdentifier("lock-digits")
                    if !creating && lock.biometricsInvalidated && note.isEmpty {
                        Text("\(biometryName) changed on this iPhone, so DLChat needs your PIN. Turn \(biometryName) on again in Safety.")
                            .font(.dl(.subheadline)).foregroundStyle(Color.dlSoft).multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("lock-biometrics-changed")
                    }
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
                                    .background(Color.dlPanel, in: RoundedRectangle.key)
                                    .overlay { RoundedRectangle.key.stroke(Color.dlEdge, lineWidth: DLStroke.hair) }
                            }
                            .accessibilityLabel("Delete last digit")
                        }
                    }
                    if creating {
                        Button(firstEntry == nil ? "Next" : "Save PIN", action: create).buttonStyle(.dlPrimary)
                            .disabled(digits.count != length).accessibilityIdentifier("lock-create")
                    } else {
                        Button("Unlock", action: submit).buttonStyle(.dlPrimary)
                            .disabled(digits.isEmpty).accessibilityIdentifier("lock-unlock")
                        if lock.biometricsOn {
                            Button {
                                Haptics.tap()
                                Task { await lock.unlockWithBiometrics() }
                            } label: {
                                Label("Unlock with \(biometryName)", systemImage: biometryName == "Touch ID" ? "touchid" : "faceid")
                            }
                            .buttonStyle(.dlSecondary).accessibilityIdentifier("lock-biometrics")
                        }
                    }
                    // Someone may only ever see this screen, so wiping must be possible from here.
                    HoldToWipeButton(onWipe: wipe).padding(.top, DLSpace.md)
                }
                .padding(.horizontal, DLSpace.md)
            }
        }
        .onAppear {
            LaunchTiming.mark("lock.appear")
            // Face ID first: reading the kind of biometry takes a moment and only changes a label.
            askForBiometrics()
            biometryName = lock.biometrics.kind ?? "Face ID"
        }
        // The lock screen goes up as DLChat leaves, so Face ID is asked for when it comes back, not then.
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            askForBiometrics()
        }
    }

    /// Asks for Face ID on its own once per lock, only while DLChat is on screen. A cancel leaves the PIN pad
    /// (and the Face ID button) without asking again, even though the sheet closing makes the app active again.
    private func askForBiometrics() {
        guard UIApplication.shared.applicationState == .active else { return }
        lock.askForBiometricsIfDue()
    }

    private func key(_ digit: String) -> some View {
        Button { Haptics.tap(); if digits.count < (creating ? length : 32) { digits.append(digit) } } label: {
            Text(digit).font(.dlMono(.title, .semibold)).foregroundStyle(Color.dlText)
                .frame(maxWidth: .infinity, minHeight: 64)
                .background(Color.dlPanel, in: RoundedRectangle.key)
                .overlay { RoundedRectangle.key.stroke(Color.dlEdge, lineWidth: DLStroke.hair) }
        }
        .accessibilityLabel(digit)
    }

    private func create() {
        let typed = digits
        digits = ""
        guard let first = firstEntry else {
            if let problem = AppLock.check(typed) { note = problem.message; return }
            firstEntry = typed
            note = ""
            return
        }
        firstEntry = nil
        guard first == typed else {
            note = "Those did not match. Start again."
            UINotificationFeedbackGenerator().notificationOccurred(.error)
            return
        }
        if let problem = lock.setPIN(typed) {
            note = problem.message
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        } else {
            note = ""
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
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
