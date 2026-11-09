import SwiftUI

/// Panic wipe and PIN. Practice, radio rules and the rest are in `SettingsView`. Opens from the shield button, which is on every main screen.
struct SafetyView: View {
    let lock: AppLock
    /// The compose model, when Safety opens over the main screen; it owns the pressure mark.
    var compose: ComposeModel?
    let wipe: () -> Bool
    let done: () -> Void
    @State private var pin = ""
    @State private var pinAgain = ""
    @State private var duress = ""
    @State private var biometricPIN = ""
    @State private var note = ""
    @FocusState private var focused: Bool

    var body: some View {
        ZStack {
            Color.dlNight.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: DLSpace.md) {
                    HStack {
                        Text("Safety").font(.dl(.title2, .semibold)).foregroundStyle(Color.dlText)
                        Spacer()
                        Button("Done") { Haptics.tap(); done() }.font(.dl(.headline)).foregroundStyle(Color.dlText)
                            .frame(minWidth: DLSize.control, minHeight: DLSize.control)
                    }
                    HoldToWipeButton { let ok = wipe(); if ok { done() }; return ok }
                    Text("Erases every group, phrase and message on this phone. It cannot be undone, so keep your phrase on paper.")
                        .font(.dl(.subheadline)).foregroundStyle(Color.dlSoft)

                    if let compose {
                        Text("Pressure mark").font(.dl(.title3, .semibold)).foregroundStyle(Color.dlText).padding(.top, DLSpace.sm)
                        Toggle("Mark my next message as sent under pressure", isOn: Bindable(compose).duress)
                            .font(.dl(.body)).foregroundStyle(Color.dlText)
                            .frame(minHeight: DLSize.control)
                            .accessibilityIdentifier("safety-pressure")
                        Text("The people who read it are warned to treat it with care. Nothing shows on your screen. It clears after you send.")
                            .font(.dl(.subheadline)).foregroundStyle(Color.dlSoft)
                    }

                    Text("PIN").font(.dl(.title3, .semibold)).foregroundStyle(Color.dlText).padding(.top, DLSpace.sm)
                    if lock.hasPIN {
                        Text("DLChat asks for your PIN every time you open it. The PIN cannot be turned off, only changed. A new PIN can be 4, 6 or 8 digits.")
                            .font(.dl(.body)).foregroundStyle(Color.dlText)
                        field("New PIN", text: $pin)
                        field("New PIN again", text: $pinAgain)
                        Button("Change PIN") {
                            // Typed twice: a mistyped new PIN would lock the person out, with only the wipe as a way back.
                            note = pin != pinAgain ? "The two PINs did not match." : lock.setPIN(pin)?.message ?? "PIN changed."
                            pin = ""; pinAgain = ""; focused = false
                        }
                        .buttonStyle(.dlSecondary).disabled(pin.isEmpty || pinAgain.isEmpty)
                        .accessibilityIdentifier("safety-change-pin")
                        Text("Duress PIN").font(.dl(.headline)).foregroundStyle(Color.dlText)
                        Text("Typing this PIN on the lock screen erases everything and opens an empty app that looks normal. The phone's stored data looks the same with or without one, so this screen never says whether one is set. Saving a new one replaces any earlier one.")
                            .font(.dl(.subheadline)).foregroundStyle(Color.dlSoft)
                        field("Duress PIN", text: $duress)
                        Button("Set duress PIN") {
                            note = lock.setDuressPIN(duress)?.message ?? "Duress PIN saved."
                            duress = ""; focused = false
                        }
                        .buttonStyle(.dlSecondary).disabled(duress.isEmpty)
                        biometricsSection
                    } else {
                        // Only right after a wipe: the app asks for a new PIN the next time it is opened, or here.
                        Text("Set a PIN of 4, 6 or 8 digits. DLChat asks for it every time you open it. There is no way to recover a forgotten PIN except the wipe.")
                            .font(.dl(.subheadline)).foregroundStyle(Color.dlSoft)
                        field("New PIN", text: $pin)
                        field("New PIN again", text: $pinAgain)
                        Button("Set PIN") {
                            note = pin != pinAgain ? "The two PINs did not match." : lock.setPIN(pin)?.message ?? "PIN set."
                            pin = ""; pinAgain = ""; focused = false
                        }
                        .buttonStyle(.dlPrimary).disabled(pin.isEmpty || pinAgain.isEmpty)
                    }
                    if !note.isEmpty {
                        Text(note).font(.dl(.subheadline, .semibold)).foregroundStyle(Color.dlText)
                            .accessibilityIdentifier("safety-note")
                    }

                }
                .padding(DLSpace.md)
                .contentShape(Rectangle()).onTapGesture { focused = false }
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .preferredColorScheme(.dark)
    }

    /// Face ID unlock: off until turned on here with the PIN.
    @ViewBuilder private var biometricsSection: some View {
        let name = lock.biometrics.kind ?? "Face ID"
        Text(name).font(.dl(.headline)).foregroundStyle(Color.dlText).padding(.top, DLSpace.sm)
        Text("Open DLChat with \(name) instead of typing your PIN. The PIN still works and is asked for again if \(name) fails or the faces on this iPhone change. Someone who holds the phone up to your face can open DLChat this way, and \(name) never erases anything, so leave it off if that could happen to you; only the typed duress PIN wipes.")
            .font(.dl(.subheadline)).foregroundStyle(Color.dlSoft)
        if lock.biometricsOn {
            Button("Turn off \(name)") {
                lock.turnOffBiometrics()
                note = "\(name) is off. DLChat asks for your PIN."
            }
            .buttonStyle(.dlSecondary).accessibilityIdentifier("safety-biometrics-off")
        } else {
            field("Your PIN", text: $biometricPIN)
            Button("Turn on \(name)") {
                let result = lock.turnOnBiometrics(pin: biometricPIN)
                note = result == .on ? "\(name) is on." : result.message.replacingOccurrences(of: "Face ID", with: name)
                biometricPIN = ""; focused = false
            }
            .buttonStyle(.dlSecondary).disabled(biometricPIN.isEmpty)
            .accessibilityIdentifier("safety-biometrics-on")
        }
    }

    private func field(_ title: String, text: Binding<String>) -> some View {
        SecureField(title, text: text)
            .keyboardType(.numberPad).textContentType(.none).autocorrectionDisabled()
            .focused($focused).dlField(focused: focused)
            .accessibilityIdentifier("safety-\(title)")
    }
}

/// The shield button that opens `SafetyView`. Always visible, never one tap to wipe.
struct SafetyButton: View {
    let action: () -> Void
    @Environment(\.colorSchemeContrast) private var contrast
    var body: some View {
        Button(action: { Haptics.tap(); action() }) {
            Image(systemName: "shield.lefthalf.filled").font(.dl(.title3, .semibold)).foregroundStyle(Color.dlText)
                .frame(width: DLSize.control, height: DLSize.control)
                .background(Color.dlPanel, in: Circle())
                .overlay { if contrast == .increased { Circle().stroke(Color.dlSoft, lineWidth: 2) } }
        }
        .accessibilityLabel("Safety and wipe")
        .accessibilityIdentifier("safety-button")
    }
}

/// Locks the app at once.
struct LockNowButton: View {
    let action: () -> Void
    @Environment(\.colorSchemeContrast) private var contrast
    var body: some View {
        Button {
            UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
            action()
        } label: {
            Image(systemName: "lock.fill").font(.dl(.title3, .semibold)).foregroundStyle(Color.dlText)
                .frame(width: DLSize.control, height: DLSize.control)
                .background(Color.dlPanel, in: Circle())
                .overlay { if contrast == .increased { Circle().stroke(Color.dlSoft, lineWidth: 2) } }
        }
        .accessibilityLabel("Lock now")
        .accessibilityIdentifier("lock-now")
    }
}
