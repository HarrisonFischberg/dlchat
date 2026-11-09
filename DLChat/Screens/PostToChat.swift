import DLCore
import SwiftUI

/// Which chat Send > Encrypt Words or Encrypt Sound posts into: a group, and one of its rooms.
struct ChatTarget: Equatable {
    var groupID: UUID
    var room: String
}

/// Pick a chat (only when there is more than one group or room) and send into it.
/// `send` returns the problem to show, or nil once it is on its way.
struct PostToChatSection: View {
    let groups: [ChatGroup]
    @Binding var target: ChatTarget
    let what: String
    let send: () -> String?
    @State private var problem: String?

    private var group: ChatGroup? { groups.first { $0.id == target.groupID } }

    var body: some View {
        VStack(alignment: .leading, spacing: DLSpace.sm) {
            Text("Send in Chat").font(.dl(.headline)).foregroundStyle(Color.dlText).accessibilityAddTraits(.isHeader)
            if groups.count > 1 {
                Picker("Chat", selection: Binding(get: { target.groupID }, set: { target = ChatTarget(groupID: $0, room: "") })) {
                    ForEach(groups) { Text($0.name).tag($0.id) }
                }
                .pickerStyle(.menu).frame(minHeight: DLSize.control, alignment: .leading)
                .accessibilityIdentifier("post-chat-group")
            }
            if let group, !group.rooms.isEmpty {
                Picker("Room", selection: $target.room) {
                    Text("Main").tag("")
                    ForEach(group.rooms, id: \.self) { Text($0).tag($0) }
                }
                .pickerStyle(.menu).frame(minHeight: DLSize.control, alignment: .leading)
            }
            Text("Posts \(what) in \(group?.name ?? "the chat"). Everyone there can tap it to decrypt it in Receive.")
                .font(.dl(.footnote)).foregroundStyle(Color.dlSoft).fixedSize(horizontal: false, vertical: true)
            if let problem {
                Label(problem, systemImage: "exclamationmark.triangle").font(.dl(.footnote)).foregroundStyle(Color.dlWarn)
                    .fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("post-chat-problem")
            }
            Button("Send in \(group?.name ?? "Chat")") { problem = send() }
                .buttonStyle(.dlPrimary).accessibilityIdentifier("post-chat-send")
        }
        .onChange(of: target) { problem = nil }
    }
}

/// Send > Encrypt Words: the sealed words, already on the clipboard, and a way to post them in Chat.
struct EncryptedWordsView: View {
    let groups: [ChatGroup]
    @State var target: ChatTarget
    /// Seals the message for a chat; nil when it could not (the Send screen says why).
    let seal: (ChatTarget) -> [String]?
    /// Posts the words in that chat; returns the problem to show, or nil once sent.
    let post: ([String], ChatTarget) -> String?
    let done: () -> Void
    @State private var words: [String] = []
    @State private var copied = false

    var body: some View {
        ZStack {
            Color.dlNight.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: DLSpace.md) {
                    HStack {
                        Text("Encrypted words").font(.dl(.title2, .bold)).foregroundStyle(Color.dlText).accessibilityAddTraits(.isHeader)
                        Spacer()
                        Button("Close") { Haptics.tap(); done() }.font(.dl(.headline)).foregroundStyle(Color.dlText)
                            .frame(minWidth: DLSize.control, minHeight: DLSize.control)
                            .accessibilityIdentifier("encrypted-words-close")
                    }
                    Text("\(words.count) words").font(.dl(.headline)).foregroundStyle(Color.dlSoft)
                    Text(words.joined(separator: " ")).font(.dl(.title3, .semibold)).foregroundStyle(Color.dlText)
                        .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                        .padding(18).frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.dlPanel, in: RoundedRectangle.panel())
                        .accessibilityIdentifier("encrypted-words")
                    Label(copied ? "Copied to your clipboard for 1 minute." : "Not copied yet.", systemImage: "doc.on.doc")
                        .font(.dl(.subheadline, .semibold)).foregroundStyle(copied ? Color.dlGo : Color.dlSoft)
                        .accessibilityIdentifier("encrypted-words-copied")
                    Text("Paste them into any chat app, or send them in Chat below. Only your group can decrypt them, in Receive.")
                        .font(.dl(.footnote)).foregroundStyle(Color.dlSoft).fixedSize(horizontal: false, vertical: true)
                    PostToChatSection(groups: groups, target: $target, what: "these words") { post(words, target) }
                }
                .padding(DLSpace.md)
            }
        }
        .preferredColorScheme(.dark)
        .onChange(of: target, initial: true) { _, chat in
            // Each chat has its own phrase, so the words are sealed again for the chat chosen.
            guard let sealed = seal(chat) else { words = []; copied = false; return }
            words = sealed
            Hygiene.copyPlaintext(sealed.joined(separator: " "))
            copied = true
        }
    }
}
