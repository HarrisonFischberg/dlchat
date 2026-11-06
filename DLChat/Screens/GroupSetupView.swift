import DLCore
import SwiftUI

/// Create a group (generate and show the phrase) or join one (type the phrase). Nothing is saved
/// until the person taps Save, so backing out leaves no trace.
struct GroupSetupView: View {
    let model: GroupModel
    /// Set when an invite link opened this screen: Join, with the phrase filled in and already checked.
    let invite: GroupInvite?
    let done: () -> Void

    @State private var joining = false
    @State private var wordCount = 15
    @State private var name = ""
    @State private var typed = ""
    @State private var prepared: PreparedGroup?
    @State private var working = false
    @State private var scanning = false
    @State private var problem: String?
    @FocusState private var focused: Bool
    @FocusState private var phraseFocused: Bool

    /// An invite arrives already checked (`checked`), so the screen opens on its result. Checking after it
    /// appeared lost the result when SwiftUI rebuilt the sheet during the link hand-off.
    init(model: GroupModel, invite: GroupInvite? = nil, checked: Result<PreparedGroup, JoinProblem>? = nil, done: @escaping () -> Void) {
        self.model = model
        self.invite = invite
        self.done = done
        _joining = State(initialValue: invite != nil)
        _typed = State(initialValue: invite?.phrase ?? "")
        _name = State(initialValue: invite?.name ?? "")
        switch checked {
        case .success(let ok): _prepared = State(initialValue: ok)
        case .failure(let found): _problem = State(initialValue: found.message)
        case nil: break
        }
    }

    var body: some View {
        ZStack {
            Color.dlNight.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HStack {
                        Text(joining ? "Join a group" : "New group").font(.dl(.largeTitle, .bold)).foregroundStyle(Color.dlText)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer()
                        Button("Close", action: done).font(.dl(.headline)).foregroundStyle(Color.dlText)
                            .lineLimit(1).fixedSize().frame(minHeight: DLSize.control)
                    }
                    if prepared == nil {
                        ModeSwitch(mode: Binding(get: { joining ? 1 : 0 }, set: { joining = $0 == 1; problem = nil }), labels: ["Create", "Join"])
                    }
                    if let prepared {
                        review(prepared)
                    } else if joining {
                        joinForm
                    } else {
                        createForm
                    }
                    if let problem {
                        Label(problem, systemImage: "exclamationmark.triangle.fill")
                            .font(.dl(.subheadline, .semibold)).foregroundStyle(Color.dlWarn)
                            .accessibilityAddTraits(.isStaticText)
                    }
                }
                .padding(DLSpace.lg)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .fullScreenCover(isPresented: $scanning) {
            QRScanView(title: "Scan the phrase", rejected: "That code is not a group phrase.",
                       onFound: { found in
                           guard let phrase = GroupInvite.phrase(fromCode: found), GroupSetupView.looksLikePhrase(phrase) else { return false }
                           typed = phrase
                           join()
                           return true
                       }) { scanning = false }
        }
        .presentationDetents([.large])
        .preferredColorScheme(.dark)
    }

    // MARK: Forms

    private var createForm: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Your group shares one phrase of random words. Read it out in person, never over the radio.")
                .font(.dl(.body)).foregroundStyle(Color.dlSoft)
            TextField("Group name (optional)", text: $name)
                .focused($focused).submitLabel(.done)
                .textInputAutocapitalization(.words).autocorrectionDisabled()
                .dlField(focused: focused) { focused = true }
            ModeSwitch(
                mode: Binding(get: { [10, 15, 20].firstIndex(of: wordCount) ?? 1 }, set: { wordCount = [10, 15, 20][$0] }),
                labels: ["10 words", "15 words", "20 words"])
            Button(working ? "Making the phrase…" : "Make the phrase") { generate() }
                .buttonStyle(.dlPrimary).disabled(working)
        }
    }

    private var joinForm: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Type the words in order, with a space between each. Capital letters do not matter.")
                .font(.dl(.body)).foregroundStyle(Color.dlSoft)
            TextField("Group name (optional)", text: $name)
                .focused($focused).submitLabel(.next)
                .textInputAutocapitalization(.words).autocorrectionDisabled()
                .onSubmit { phraseFocused = true }
                .dlField(focused: focused) { focused = true }
            TextField("The phrase", text: $typed, axis: .vertical)
                .focused($phraseFocused).submitLabel(.done)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .keyboardType(.asciiCapable).textContentType(.none)
                .dlField(focused: phraseFocused, minHeight: 140) { phraseFocused = true }
                .accessibilityIdentifier("join-phrase")
            Button(working ? "Checking…" : "Check the phrase") { join() }
                .buttonStyle(.dlPrimary).disabled(working || typed.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            Button("Scan the phrase QR code") { focused = false; phraseFocused = false; scanning = true }
                .buttonStyle(.dlSecondary).disabled(working).accessibilityIdentifier("scan-phrase")
        }
    }

    private func review(_ prepared: PreparedGroup) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(joining ? (invite == nil ? "Phrase accepted. Check the safety words below match the other phones."
                                          : "Ask the person who invited you to read their three safety words aloud. Join only if all three match.")
                         : "Share these \(prepared.phrase.indices.count) words in person, never over the radio.")
                .font(.dl(.body)).foregroundStyle(Color.dlSoft)
            if !joining {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: DLSpace.xs), count: 3), spacing: DLSpace.xs) {
                    ForEach(Array(prepared.phrase.words.enumerated()), id: \.offset) { n, w in
                        VStack(spacing: 2) {
                            Text("\(n + 1)").font(.caption2).foregroundStyle(Color.dlSoft).monospacedDigit()
                            Text(w).font(.dl(.headline, .bold)).foregroundStyle(Color.dlText).minimumScaleFactor(0.7).lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, minHeight: 64)
                        .background(Color.dlPanel, in: RoundedRectangle.panel(DLRadius.chip))
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            if !joining { invitePanel(GroupInvite(phrase: prepared.phrase.text, name: name)) }
            VStack(alignment: .leading, spacing: 4) {
                Text(prepared.safetyWords.joined(separator: " · ")).font(.dl(.title2, .bold)).foregroundStyle(Color.dlText)
                Text("Safety words. Everyone's phone should show these same three. If one differs, someone entered the phrase wrong.")
                    .font(.footnote).foregroundStyle(Color.dlSoft)
            }
            .accessibilityElement(children: .combine)
            Button(joining ? "Join group" : "Save group") { save(prepared) }.buttonStyle(.dlPrimary)
            Button("Start over") { self.prepared = nil; problem = nil }.buttonStyle(.dlSecondary)
        }
    }

    /// The invite as a QR code (scannable by the iPhone Camera or DLChat's Join) and, behind a warning, as a message.
    private func invitePanel(_ invite: GroupInvite) -> some View {
        VStack(alignment: .leading, spacing: DLSpace.sm) {
            QRCodeBox(text: invite.url.absoluteString, label: "QR code holding the group invite")
                .accessibilityIdentifier("phrase-qr")
            Text("Others scan this with the iPhone Camera, or in DLChat under Join.")
                .font(.dl(.footnote)).foregroundStyle(Color.dlSoft)
            Text("Sending the invite by message keeps the phrase in Messages and iCloud backups. Anyone who later gets into either phone or iCloud account can read every group message. In person is safer.")
                .font(.dl(.footnote)).foregroundStyle(Color.dlWarn)
            ShareLink(item: invite.url, message: Text("Join my DLChat group: tap the link on an iPhone with DLChat installed, then check the three safety words with me by voice.")) {
                Text("Send invite by message")
            }
            .buttonStyle(.dlSecondary).accessibilityIdentifier("share-invite")
        }
    }

    /// A phrase code is the group's words separated by spaces. Message codes and other codes are not.
    static func looksLikePhrase(_ text: String) -> Bool {
        Phrase.lengths.contains(text.split(whereSeparator: \.isWhitespace).count)
    }

    // MARK: Actions

    private func generate() {
        focused = false; working = true; problem = nil
        Task {
            defer { working = false }
            do { prepared = try await model.prepareNew(words: wordCount) } catch { problem = "Could not make a random phrase. Try again." }
        }
    }

    private func join() {
        focused = false; phraseFocused = false; working = true; problem = nil
        Task {
            defer { working = false }
            switch await model.prepareJoin(typed) {
            case .success(let ok): prepared = ok
            case .failure(let found): problem = found.message
            }
        }
    }

    private func save(_ prepared: PreparedGroup) {
        do {
            try model.save(name: name, prepared: prepared)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            done()
        } catch let found as JoinProblem {
            problem = found.message
        } catch {
            problem = "Could not save the group on this phone."
        }
    }
}
