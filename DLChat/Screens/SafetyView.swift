import SwiftUI

/// Panic wipe and PIN settings. Opens from the shield button, which is on every main screen.
struct SafetyView: View {
    let lock: AppLock
    let wipe: () -> Void
    let done: () -> Void
    @State private var pin = ""
    @State private var duress = ""
    @State private var note = ""
    @State private var practicing = Launch().screen == .practice
    @State private var showingRules = Launch().screen == .radio
    @FocusState private var focused: Bool

    var body: some View {
        ZStack {
            Color.dlNight.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: DLSpace.md) {
                    HStack {
                        Text("Safety").font(.dl(.title2, .semibold)).foregroundStyle(Color.dlText)
                        Spacer()
                        Button("Done", action: done).font(.dl(.headline)).foregroundStyle(Color.dlText)
                            .frame(minWidth: DLSize.control, minHeight: DLSize.control)
                    }
                    HoldToWipeButton { wipe(); done() }
                    Text("Erases every group, phrase and message on this phone. It cannot be undone, so keep your phrase on paper.")
                        .font(.dl(.subheadline)).foregroundStyle(Color.dlSoft)

                    Text("PIN").font(.dl(.title3, .semibold)).foregroundStyle(Color.dlText).padding(.top, DLSpace.sm)
                    if lock.hasPIN {
                        Text("A PIN is set. The app asks for it each time you come back to it.")
                            .font(.dl(.body)).foregroundStyle(Color.dlText)
                        Text("Duress PIN").font(.dl(.headline)).foregroundStyle(Color.dlText)
                        Text("Typing this PIN on the lock screen erases everything and opens an empty app that looks normal. Someone who examines the phone's stored data may be able to tell that a second PIN exists.")
                            .font(.dl(.subheadline)).foregroundStyle(Color.dlSoft)
                        field("Duress PIN", text: $duress)
                        Button(lock.hasDuressPIN ? "Change duress PIN" : "Set duress PIN") {
                            note = lock.setDuressPIN(duress)?.message ?? "Duress PIN saved."
                            duress = ""; focused = false
                        }
                        .buttonStyle(.dlSecondary).disabled(duress.isEmpty)
                        Button("Remove PIN") {
                            lock.removePINs(); note = "PIN removed."
                        }
                        .buttonStyle(.dlSecondary)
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

                    Text("Practice and radio rules").font(.dl(.title3, .semibold)).foregroundStyle(Color.dlText).padding(.top, DLSpace.sm)
                    Text("Try sending and receiving without a radio, or read the radio rules notice again.")
                        .font(.dl(.subheadline)).foregroundStyle(Color.dlSoft)
                    Button("Practice drill") { practicing = true }
                        .buttonStyle(.dlSecondary).accessibilityIdentifier("practice-open")
                    Button("Radio rules") { showingRules = true }
                        .buttonStyle(.dlSecondary).accessibilityIdentifier("radio-rules-open")
                }
                .padding(DLSpace.md)
                .contentShape(Rectangle()).onTapGesture { focused = false }
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $practicing) { PracticeView { practicing = false } }
        .sheet(isPresented: $showingRules) { RadioNoticeView { showingRules = false } }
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
    var body: some View {
        Button(action: action) {
            Image(systemName: "shield.lefthalf.filled").font(.dl(.title3, .semibold)).foregroundStyle(Color.dlText)
                .frame(width: DLSize.control, height: DLSize.control)
                .background(Color.dlPanel, in: Circle())
        }
        .accessibilityLabel("Safety and wipe")
        .accessibilityIdentifier("safety-button")
    }
}
