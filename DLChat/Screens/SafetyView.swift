import SwiftUI

/// Panic wipe and PIN. Practice, radio rules and the rest are in `SettingsView`. Opens from the shield button, which is on every main screen.
struct SafetyView: View {
    let lock: AppLock
    /// The compose model, when Safety opens over the main screen; it owns the pressure mark.
    var compose: ComposeModel?
    let wipe: () -> Bool
    let done: () -> Void
    @State private var pin = ""
    @State private var confirmRemove = false
    @State private var duress = ""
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
                        Text("A PIN is set. The app asks for it each time you come back to it.")
                            .font(.dl(.body)).foregroundStyle(Color.dlText)
                        Text("Duress PIN").font(.dl(.headline)).foregroundStyle(Color.dlText)
                        Text("Typing this PIN on the lock screen erases everything and opens an empty app that looks normal. The phone's stored data looks the same with or without one, so this screen never says whether one is set. Saving a new one replaces any earlier one.")
                            .font(.dl(.subheadline)).foregroundStyle(Color.dlSoft)
                        field("Duress PIN", text: $duress)
                        Button("Set duress PIN") {
                            note = lock.setDuressPIN(duress)?.message ?? "Duress PIN saved."
                            duress = ""; focused = false
                        }
                        .buttonStyle(.dlSecondary).disabled(duress.isEmpty)
                        Button("Remove PIN") { confirmRemove = true }
                            .buttonStyle(.dlSecondary).accessibilityIdentifier("safety-remove-pin")
                            .confirmationDialog("Remove the PIN and the duress PIN?", isPresented: $confirmRemove, titleVisibility: .visible) {
                                Button("Remove both PINs", role: .destructive) { Haptics.tap(); lock.removePINs(); note = "PIN removed." }
                            } message: {
                                Text("The app will no longer lock. You would set new PINs to bring the lock back.")
                            }
                    } else {
                        Text("A PIN of \(AppLock.minimumLength) or more digits locks the app each time you leave it. There is no way to recover a forgotten PIN except the wipe.")
                            .font(.dl(.subheadline)).foregroundStyle(Color.dlSoft)
                        field("New PIN", text: $pin)
                        Button("Set PIN") {
                            note = lock.setPIN(pin)?.message ?? "PIN set."
                            pin = ""; focused = false
                        }
                        .buttonStyle(.dlPrimary).disabled(pin.isEmpty)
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

/// Locks the app at once when a PIN is set.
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
