import DLCore
import ImageIO
import PhotosUI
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
    @State private var makingPicture = false
    @State private var pickedPhoto: PhotosPickerItem?
    @State private var lockedPicture: [UInt8]?
    @State private var pictureSlots = PicturePasswordSlots()
    @FocusState private var focusedSlot: Int?

    /// An invite arrives already checked (`checked`), so the screen opens on its result. Checking after it
    /// appeared lost the result when SwiftUI rebuilt the sheet during the link hand-off.
    /// `joinFirst` opens on Join (first run, "I have an invite").
    init(model: GroupModel, invite: GroupInvite? = nil, checked: Result<PreparedGroup, JoinProblem>? = nil,
         joinFirst: Bool = false, done: @escaping () -> Void) {
        self.model = model
        self.invite = invite
        self.done = done
        _joining = State(initialValue: invite != nil || joinFirst)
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
                        Button("Close") { Haptics.tap(); done() }.font(.dl(.headline)).foregroundStyle(Color.dlText)
                            .lineLimit(1).fixedSize().frame(minHeight: DLSize.control)
                    }
                    if prepared == nil {
                        ModeSwitch(mode: Binding(get: { joining ? 1 : 0 }, set: { joining = $0 == 1; problem = nil }), labels: ["Create", "Join"])
                    }
                    if let prepared {
                        review(prepared)
                    } else if joining && lockedPicture != nil {
                        pictureUnlock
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
        .sheet(isPresented: $makingPicture) {
            if let prepared { PictureInviteView(phrase: prepared.phrase, name: name) { makingPicture = false } }
        }
        .onChange(of: pickedPhoto) { _, item in if let item { openPicture(item) } }
        .task { await openDemoPicture() }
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
                .proseKeyboard(.words)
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
                .proseKeyboard(.words)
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
            PhotosPicker(selection: $pickedPhoto, matching: .images) { Text("Open a picture invite") }
                .buttonStyle(.dlSecondary).disabled(working).accessibilityIdentifier("open-picture")
        }
    }

    /// After a picture invite is picked: only the password, so it cannot end up below the fold. One
    /// numbered box per word, matching the numbers on the sender's screen.
    private var pictureUnlock: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Picture invite found. Type the password words your friend told you, word 1 in box 1.")
                .font(.dl(.body)).foregroundStyle(Color.dlText)
            // The friend says how many; the picture does not.
            Picker("Password length", selection: Binding(get: { pictureSlots.count }, set: { pictureSlots.resize(to: $0) })) {
                ForEach(Array(PictureInvite.passwordWordCounts), id: \.self) { Text("\($0) words").tag($0) }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("picture-password-length")
            ForEach(0..<pictureSlots.count, id: \.self) { index in
                passwordSlot(index)
            }
            Button(working ? "Unlocking…" : "Unlock the picture", action: unlockPicture)
                .buttonStyle(.dlPrimary)
                .disabled(working || pictureSlots.isEmpty)
            Button("Use a different way") { lockedPicture = nil; pictureSlots = PicturePasswordSlots(); problem = nil }
                .buttonStyle(.dlSecondary)
        }
        .onAppear { focusedSlot = 0 }
    }

    /// Box `index` (shown as index + 1). A space or a pasted run of words moves on to the next boxes.
    private func passwordSlot(_ index: Int) -> some View {
        let isLast = index == pictureSlots.count - 1
        return HStack(spacing: DLSpace.sm) {
            SlotNumber(number: index + 1)
            TextField("Word \(index + 1)", text: Binding(
                get: { pictureSlots.words.indices.contains(index) ? pictureSlots.words[index] : "" },
                set: { text in if let next = pictureSlots.enter(text, at: index), next != index { focusedSlot = next } }))
                .focused($focusedSlot, equals: index)
                .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.asciiCapable)
                .textContentType(.none)
                .submitLabel(isLast ? .go : .next)
                .onSubmit { if isLast { unlockPicture() } else { focusedSlot = index + 1 } }
                .dlField(focused: focusedSlot == index) { focusedSlot = index }
                .accessibilityLabel("Word \(index + 1) of \(pictureSlots.count)")
                .accessibilityIdentifier("picture-password-slot-\(index + 1)")
        }
    }

    private func review(_ prepared: PreparedGroup) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(joining ? (invite == nil ? "Phrase accepted. Check the safety words below match the other phones."
                                          : "This came from a link, which anyone can make. Join only if the person you expect reads you these same three safety words aloud.")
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

    /// The invite as a QR code (scannable by the iPhone Camera or DLChat's Join). No plain link to send:
    /// it would leave the phrase in chat history and backups. The picture invite is the way to send one.
    private func invitePanel(_ invite: GroupInvite) -> some View {
        VStack(alignment: .leading, spacing: DLSpace.sm) {
            QRCodeBox(text: invite.url.absoluteString, label: "QR code holding the group invite")
                .accessibilityIdentifier("phrase-qr")
            Text("Others scan this with the iPhone Camera, or in DLChat under Join.")
                .font(.dl(.footnote)).foregroundStyle(Color.dlSoft)
            Button("Make a picture invite") { makingPicture = true }
                .buttonStyle(.dlSecondary).accessibilityIdentifier("make-picture")
            Text("Safer by message: a painted picture of your group, locked with words you say out loud.")
                .font(.dl(.footnote)).foregroundStyle(Color.dlSoft)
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

    /// Reads the frame of a picked photo; the password is asked for next.
    private func openPicture(_ item: PhotosPickerItem) {
        problem = nil; lockedPicture = nil; pictureSlots = PicturePasswordSlots()
        Task {
            let data = try? await item.loadTransferable(type: Data.self)
            pickedPhoto = nil
            let payload = await Task.detached { () -> [UInt8]? in
                guard let data, let source = CGImageSourceCreateWithData(data as CFData, nil),
                      let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
                return PictureInvite.read(image)
            }.value
            if let payload { lockedPicture = payload }
            else { problem = "That picture is not a DLChat invite, or it was cropped. Use the whole picture, or a screenshot that shows all of it, and try again." }
        }
    }

    /// UI tests only (`-seed-demo -demo-picture-invite`): Join opens on a throwaway picture invite whose
    /// password is `demoPicturePassword`, since a test cannot pick a photo from the library.
    static let demoPicturePassword = "maple river stone owl badge"
    private func openDemoPicture() async {
        let arguments = ProcessInfo.processInfo.arguments
        guard arguments.contains("-seed-demo"), arguments.contains("-demo-picture-invite"), invite == nil else { return }
        let password = Self.demoPicturePassword
        let payload = await Task.detached { () -> [UInt8]? in
            guard let phrase = try? Phrase.generate(words: 10),
                  let image = try? PictureInvite.render(phrase: phrase, name: "Porch", password: password)
            else { return nil }
            return PictureInvite.read(image)
        }.value
        guard let payload else { return }
        joining = true; lockedPicture = payload
    }

    private func unlockPicture() {
        // Any entry can be tried, so the screen never hints how many words the password has.
        guard let payload = lockedPicture, !pictureSlots.isEmpty else { return }
        focusedSlot = nil
        let password = pictureSlots.password
        working = true; problem = nil
        Task {
            let result = await Task.detached { Result { try PictureInvite.unlock(payload, password: password) } }.value
            working = false
            switch result {
            case .success(let opened):
                typed = opened.phrase.text
                if name.trimmingCharacters(in: .whitespaces).isEmpty { name = opened.name }
                lockedPicture = nil; pictureSlots = PicturePasswordSlots()
                join()
            case .failure(PictureInvite.UnlockError.wrongPassword):
                problem = "Those words do not open this picture. Check each word and its number with your friend."
            case .failure:
                problem = "This picture is damaged. Ask your friend to send it again."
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
