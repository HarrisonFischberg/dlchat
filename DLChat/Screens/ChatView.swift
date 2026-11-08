import DLCore
import SwiftUI

/// The group's conversation: what was sent and received, by any way, oldest first, with a box to
/// send online. The first visit asks once whether to go online, and says what relays can see.
struct ChatView: View {
    let groups: GroupModel
    let compose: ComposeModel
    let online: OnlineModel
    let mesh: MeshtasticModel
    /// Read from the Vault only when something changed, never per redraw: each read decrypts the store.
    @State private var messages: [StoredMessage] = []
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showingMap = false

    private var group: ChatGroup? { groups.activeGroup }

    private struct ReloadKey: Equatable { let group: UUID?, version: Int, transient: Int, unkept: Int }

    private func reload() {
        guard let group else { messages = []; return }
        let stored = groups.chatMessages(groupID: group.id)
        let fresh = (stored + (online.transient + online.unkept).filter { $0.groupID == group.id }).sorted { $0.recordedAt < $1.recordedAt }
        // Only a message added to the same conversation animates in; switching groups swaps at once.
        let added = !messages.isEmpty && fresh.count > messages.count && fresh.first?.id == messages.first?.id
        if added && !reduceMotion { withAnimation(.snappy(duration: 0.25)) { messages = fresh } } else { messages = fresh }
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
                ChatComposer(compose: compose, onSend: send)
            }
        }
        .onChange(of: ReloadKey(group: group?.id, version: groups.chatVersion, transient: online.transient.count, unkept: online.unkept.count), initial: true) { reload() }
    }

    // MARK: Ask once

    private var askOnce: some View {
        VStack(alignment: .leading, spacing: DLSpace.md) {
            Text("Chat online?").font(.dl(.title2, .bold)).foregroundStyle(Color.dlText)
                .accessibilityAddTraits(.isHeader)
            Text("Send your group's messages over the internet through public relays, like a normal chat app. They're sealed with your phrase first, so relays see only that this phone posted, when, and roughly how much. Never the words, the group or the phrase.")
                .font(.dl(.body)).foregroundStyle(Color.dlText).fixedSize(horizontal: false, vertical: true)
            Text("Tor hides your internet address from relays. It's on by default and can take a minute to connect. Words, tones and QR still work with no internet.")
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
        HStack(alignment: .firstTextBaseline, spacing: DLSpace.xs) {
            Circle().fill(statusColor).frame(width: 8, height: 8)
                .dlGlow(statusColor == .dlGo, radius: 6)
                .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 1 }
                .accessibilityHidden(true)
            Text(statusText.uppercased()).dlCaps(.caption).accessibilityLabel(statusText).foregroundStyle(online.torFailed && online.torOn ? Color.dlWarn : Color.dlSoft)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: DLSpace.xs)
            if !online.isOn {
                Button("Turn on") { online.setEnabled(true) }.font(.dl(.footnote, .semibold)).foregroundStyle(Color.dlGo)
                    .frame(minHeight: DLSize.control).accessibilityIdentifier("online-turn-on")
            } else if online.torOn, online.torFailed {
                Button("Try again") { online.retryTor() }.font(.dl(.footnote, .semibold)).foregroundStyle(Color.dlGo)
                    .frame(minHeight: DLSize.control).accessibilityIdentifier("tor-retry")
            }
        }
        .padding(.horizontal, DLSpace.md).padding(.top, DLSpace.sm)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("online-status")
    }

    private var radioStatus: some View {
        HStack(spacing: DLSpace.xs) {
            Circle().fill(mesh.isReady ? Color.dlGo : Color.dlSoft).frame(width: 8, height: 8).dlGlow(mesh.isReady, radius: 6).accessibilityHidden(true)
            let radioText = "Radio · " + (mesh.problem ?? MeshStatus.text(mesh))
            Text(radioText.uppercased()).dlCaps(.caption).accessibilityLabel(radioText)
                .foregroundStyle(mesh.problem != nil || mesh.licensed ? Color.dlWarn : Color.dlSoft)
            Spacer()
            Button("Map") { showingMap = true }.font(.dl(.footnote, .semibold)).foregroundStyle(Color.dlGo)
                .frame(minWidth: DLSize.control, minHeight: DLSize.control).accessibilityIdentifier("chat-meshmap")
        }
        .sheet(isPresented: $showingMap) { MeshMapView(mesh: mesh, online: online) { showingMap = false } }
        .padding(.horizontal, DLSpace.md).padding(.top, 4)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("radio-status")
    }

    private var statusColor: Color {
        if online.isOn, online.torOn, online.torFailed { return .dlWarn }
        return online.isOn && online.connected > 0 ? .dlGo : .dlSoft
    }

    private var statusText: String {
        // Says which route this is (relays) and whether Tor carries it, so it reads apart from the radio line.
        guard online.isOn else { return "Relays · Online chat is off" }
        if online.torOn, online.torPort == nil {
            return online.torFailed ? "Relays · Tor could not connect. Nothing is sent online." : "Relays · connecting to Tor \(online.torProgress)%"
        }
        let route = online.torOn ? "via Tor" : "no Tor"
        switch online.connected {
        case 0: return "Relays · none reached yet · messages wait"
        case 1: return "Relays · 1 reached \(route)"
        default: return "Relays · \(online.connected) reached \(route)"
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
                    ForEach(messages) { bubble($0).id($0.id).transition(.move(edge: .bottom).combined(with: .opacity)) }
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
            // Yours: bone with dark ink. Received: panel with a hairline. The tight corner points at the speaker.
            let warn: Color = mine ? .dlWarnOnBone : .dlWarn
            let shape = UnevenRoundedRectangle(topLeadingRadius: DLRadius.bubble, bottomLeadingRadius: mine ? DLRadius.bubble : 6,
                                               bottomTrailingRadius: mine ? 6 : DLRadius.bubble, topTrailingRadius: DLRadius.bubble, style: .continuous)
            VStack(alignment: mine ? .trailing : .leading, spacing: 4) {
                Text(m.text).font(.dl(.body, mine ? .medium : .regular)).foregroundStyle(mine ? Color.dlNight : Color.dlText)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                // Red only when it will not go out; waiting for a connection is normal, so it stays quiet.
                let stuck = m.via == "queued" && !online.isOn
                Text(detail(m)).font(.dl(.caption, .semibold)).foregroundStyle(stuck ? warn : (mine ? Color.dlInkSoft : Color.dlSoft))
                if m.duress {
                    Label("Sent under pressure", systemImage: "exclamationmark.triangle")
                        .font(.dl(.caption, .semibold)).foregroundStyle(warn)
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            .background(mine ? Color.dlText : Color.dlPanel, in: shape)
            .overlay { if !mine { shape.stroke(Color.dlHairline, lineWidth: 1) } }
            if !mine { Spacer(minLength: 48) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel((mine ? "You: " : "Received: ") + m.text + ". " + detail(m))
    }

    private func detail(_ m: StoredMessage) -> String {
        var parts: [String] = []
        if !m.room.isEmpty { parts.append("Room \(m.room)") }
        // Our own: the moment we sent it. Received: the sender's time, which the format keeps coarse.
        let when = m.isOutgoing ? m.recordedAt : m.sentAt
        parts.append(when.formatted(date: Calendar.current.isDateInToday(when) ? .omitted : .abbreviated, time: .shortened))
        if m.isOutgoing {
            switch m.via {
            case "queued": parts.append(online.isOn ? "waiting for a connection" : "not sent: online chat is off")
            case "nearby": parts.append("sent nearby")
            case let via?:
                // Name every route that took it: the radio, and relays with or without Tor.
                let routes = via.split(separator: "+").compactMap { route -> String? in
                    let relays = m.relays.map { $0 == 1 ? "1 relay" : "\($0) relays" }
                    switch route {
                    case "radio": return "by radio"
                    case "online-tor": return relays.map { "\($0) via Tor" } ?? "sending"
                    case "online-direct": return relays.map { "\($0), no Tor" } ?? "sending"
                    case "online": return relays.map { "on \($0)" } ?? "sending"
                    default: return nil
                    }
                }
                if !routes.isEmpty { parts.append("sent " + routes.joined(separator: " + ")) }
            case nil: break
            }
        }
        if online.transient.contains(where: { $0.id == m.id }) { parts.append("not saved on either phone") }
        if online.unkept.contains(where: { $0.id == m.id }) { parts.append("not kept on this phone") }
        return parts.joined(separator: " · ")
    }

    /// Returns a problem to show under the field, or nil once the message is on its way. Publishing
    /// runs in the background so the next message can be typed at once.
    private func send() -> String? {
        guard let group, let wire = compose.prepareNearby() else { return nil }
        // Every carrier drops a frame over this size, so say so before the field is cleared.
        guard wire.count <= NearbyWire.maxBytes else {
            return "Too long to send by chat. Shorten it by about \((wire.count - NearbyWire.maxBytes) * 100 / wire.count + 1)%."
        }
        guard let keySet = groups.keySets().first(where: { $0.groupID == group.id && $0.room == (group.rooms.contains(compose.room) ? compose.room : "") })
        else { return "This group's key is missing. Join it again with its phrase." }
        let byRadio = mesh.send(wire)
        compose.text = ""
        compose.readOnce = false
        compose.duress = false  // the hidden duress mark applies to one message only
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        Task { await online.send(wire: wire, keySet: keySet, sentBy: byRadio ? "radio" : nil) }
        return nil
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.dl(.subheadline)).foregroundStyle(Color.dlSoft)
            .frame(maxWidth: .infinity, alignment: .leading).padding(DLSpace.md)
    }
}

/// The message box. Its own view, so typing redraws only this, not the conversation above it.
private struct ChatComposer: View {
    let compose: ComposeModel
    let onSend: () -> String?
    @FocusState private var focused: Bool
    @State private var problem: String?

    var body: some View {
        VStack(alignment: .leading, spacing: DLSpace.xs) {
            if let note = problem ?? compose.problem {
                Label(note, systemImage: "exclamationmark.triangle").font(.dl(.footnote)).foregroundStyle(Color.dlWarn)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("chat-problem")
            }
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
                    .font(.dl(.body))
                    .foregroundStyle(Color.dlText)
                    .textInputAutocapitalization(.sentences).autocorrectionDisabled()
                    .padding(.vertical, 12)
                    .frame(minHeight: DLSize.control)
                    .accessibilityIdentifier("chat-field")
                    .onChange(of: compose.text) { problem = nil }
                Button { problem = onSend() } label: {
                    Image(systemName: "arrow.up").font(.dl(.title3, .bold)).foregroundStyle(Color.dlNight)
                        .frame(width: DLSize.control, height: DLSize.control)
                        .background(Color.dlGo, in: Circle())
                        .dlGlow(compose.count > 0, radius: 10)
                }
                .disabled(compose.count == 0)
                .opacity(compose.count == 0 ? 0.4 : 1)
                .accessibilityLabel("Send")
                .accessibilityIdentifier("chat-send")
            }
            // One pill holds read-once, the field and Send; it grows into a rounded box for long text.
            .padding(4)
            .background(Color.dlPanel, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).stroke(Color.dlHairline, lineWidth: 1))
        }
        .padding(.horizontal, DLSpace.md).padding(.vertical, DLSpace.xs)
    }
}
