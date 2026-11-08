import DLCore
import SwiftUI

/// The group's conversation: what was sent and received, by any way, oldest first, with a box to
/// send online. The first visit asks once whether to go online, and says what relays can see.
struct ChatView: View {
    let groups: GroupModel
    let compose: ComposeModel
    let online: OnlineModel
    let nearby: NearbyModel
    let mesh: MeshtasticModel
    @FocusState private var focused: Bool
    @State private var sending = false

    private var group: ChatGroup? { groups.activeGroup }

    private var messages: [StoredMessage] {
        guard let group else { return [] }
        _ = groups.chatVersion  // reload when a message is stored
        let stored = groups.chatMessages(groupID: group.id)
        return (stored + online.transient.filter { $0.groupID == group.id }).sorted { $0.recordedAt < $1.recordedAt }
    }

    var body: some View {
        VStack(spacing: 0) {
            if group == nil {
                note("Create or join a group first (top left).")
                Spacer()
            } else if online.enabled == nil {
                askOnce
                Spacer()
            } else {
                status
                if mesh.isOn { radioStatus }
                conversation
                composer
            }
        }
    }

    // MARK: Ask once

    private var askOnce: some View {
        VStack(alignment: .leading, spacing: DLSpace.md) {
            Text("Chat online?").font(.dl(.title2, .bold)).foregroundStyle(Color.dlText)
                .accessibilityAddTraits(.isHeader)
            Text("When there is internet, DLChat can send your group's messages through public relays, like a normal chat app. Messages are sealed with your phrase first: relays see only that this phone posted something, when, and its rough size. Never the words, the group or the phrase.")
                .font(.dl(.body)).foregroundStyle(Color.dlText).fixedSize(horizontal: false, vertical: true)
            Text("Your internet address is hidden from relays by Tor, which is on unless you turn it off in Settings. Connecting through Tor can take a minute. Words, tones, QR and Nearby keep working with no internet at all.")
                .font(.dl(.subheadline)).foregroundStyle(Color.dlSoft).fixedSize(horizontal: false, vertical: true)
            Button("Turn on online chat") { online.setEnabled(true) }
                .buttonStyle(.dlPrimary).accessibilityIdentifier("online-on")
            Button("Not now") { online.setEnabled(false) }
                .buttonStyle(.dlSecondary).accessibilityIdentifier("online-not-now")
        }
        .padding(18).background(Color.dlPanel, in: RoundedRectangle.panel())
        .padding(.horizontal, DLSpace.md).padding(.top, DLSpace.sm)
    }

    // MARK: Status

    private var status: some View {
        HStack(spacing: DLSpace.xs) {
            Circle().fill(online.isOn && online.connected > 0 ? Color.dlGo : Color.dlSoft).frame(width: 8, height: 8)
                .accessibilityHidden(true)
            Text(statusText).font(.dl(.footnote)).foregroundStyle(Color.dlSoft)
            Spacer()
            if !online.isOn {
                Button("Turn on") { online.setEnabled(true) }.font(.dl(.footnote, .semibold)).foregroundStyle(Color.dlGo)
                    .frame(minHeight: DLSize.control).accessibilityIdentifier("online-turn-on")
            }
        }
        .padding(.horizontal, DLSpace.md).padding(.top, DLSpace.sm)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("online-status")
    }

    private var radioStatus: some View {
        HStack(spacing: DLSpace.xs) {
            Circle().fill(mesh.isReady ? Color.dlGo : Color.dlSoft).frame(width: 8, height: 8).accessibilityHidden(true)
            Text(mesh.problem ?? MeshStatus.text(mesh)).font(.dl(.footnote))
                .foregroundStyle(mesh.problem != nil || mesh.licensed ? Color.dlWarn : Color.dlSoft)
            Spacer()
        }
        .padding(.horizontal, DLSpace.md).padding(.top, 4)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("radio-status")
    }

    private var statusText: String {
        guard online.isOn else { return "Online chat is off. Messages you receive any way still show here." }
        if let tor = TorStatus.text(online), online.torPort == nil { return tor }
        let over = online.torOn ? ", over Tor" : ""
        switch online.connected {
        case 0: return "No relay reached yet. Messages wait and go out when one is."
        case 1: return "Online through 1 relay" + over
        default: return "Online through \(online.connected) relays" + over
        }
    }

    // MARK: Conversation

    private var conversation: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: DLSpace.sm) {
                    if messages.isEmpty {
                        note("No messages yet. Say hello, or open one on Receive.")
                    }
                    ForEach(messages) { bubble($0).id($0.id) }
                }
                .padding(DLSpace.md)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: messages.last?.id, initial: true) { _, last in
                if let last { withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(last, anchor: .bottom) } }
            }
        }
    }

    private func bubble(_ m: StoredMessage) -> some View {
        let mine = m.isOutgoing
        return HStack {
            if mine { Spacer(minLength: 48) }
            VStack(alignment: mine ? .trailing : .leading, spacing: 4) {
                Text(m.text).font(.dl(.body)).foregroundStyle(Color.dlText)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                Text(detail(m)).font(.dl(.caption)).foregroundStyle(m.via == "queued" ? Color.dlWarn : Color.dlSoft)
                if m.duress {
                    Label("Sent under pressure", systemImage: "exclamationmark.triangle")
                        .font(.dl(.caption, .semibold)).foregroundStyle(Color.dlWarn)
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            .background(mine ? Color.dlGo.opacity(0.18) : Color.dlPanel, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            if !mine { Spacer(minLength: 48) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel((mine ? "You: " : "Received: ") + m.text + ". " + detail(m))
    }

    private func detail(_ m: StoredMessage) -> String {
        var parts: [String] = []
        if !m.room.isEmpty { parts.append("Room \(m.room)") }
        // Our own: the moment we sent it. Received: the sender's time, which the format keeps coarse.
        parts.append((m.isOutgoing ? m.recordedAt : m.sentAt).formatted(date: .omitted, time: .shortened))
        if m.isOutgoing {
            switch m.via {
            case "queued": parts.append("waiting for a connection")
            case "online": if let n = m.relays { parts.append(n == 1 ? "1 server took it" : "\(n) servers took it") } else { parts.append("sending") }
            case "nearby": parts.append("sent nearby")
            case "radio": parts.append("sent by radio")
            default: break
            }
        }
        if online.transient.contains(where: { $0.id == m.id }) { parts.append("read once, not kept") }
        return parts.joined(separator: " · ")
    }

    // MARK: Composer

    private var composer: some View {
        HStack(alignment: .bottom, spacing: DLSpace.xs) {
            Button { compose.readOnce.toggle() } label: {
                Image(systemName: compose.readOnce ? "eye.slash.fill" : "eye")
                    .font(.dl(.headline)).foregroundStyle(compose.readOnce ? Color.dlGo : Color.dlSoft)
                    .frame(width: DLSize.control, height: DLSize.control)
            }
            .accessibilityLabel("Read once")
            .accessibilityValue(compose.readOnce ? "On" : "Off")
            .accessibilityIdentifier("chat-read-once")
            TextField("Message", text: Bindable(compose).text, axis: .vertical)
                .lineLimit(1...5)
                .focused($focused)
                .textInputAutocapitalization(.sentences).autocorrectionDisabled()
                .padding(.horizontal, 14).padding(.vertical, 10)
                .frame(minHeight: DLSize.control)
                .background(Color.dlPanel, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .accessibilityIdentifier("chat-field")
            Button(action: send) {
                Image(systemName: "arrow.up.circle.fill").font(.system(size: 34)).foregroundStyle(Color.dlGo)
                    .frame(width: DLSize.control, height: DLSize.control)
            }
            .disabled(compose.count == 0 || sending)
            .accessibilityLabel("Send")
            .accessibilityIdentifier("chat-send")
        }
        .padding(.horizontal, DLSpace.md).padding(.vertical, DLSpace.xs)
    }

    private func send() {
        guard let group, let wire = compose.prepareNearby(),
              let keySet = groups.keySets().first(where: { $0.groupID == group.id && $0.room == (group.rooms.contains(compose.room) ? compose.room : "") })
        else { return }
        sending = true
        if nearby.peers > 0 { nearby.send(wire) }
        let byRadio = mesh.send(wire)
        compose.text = ""
        compose.readOnce = false
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        Task {
            await online.send(wire: wire, keySet: keySet, sentBy: byRadio ? "radio" : nil)
            sending = false
        }
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.dl(.subheadline)).foregroundStyle(Color.dlSoft)
            .frame(maxWidth: .infinity, alignment: .leading).padding(DLSpace.md)
    }
}
