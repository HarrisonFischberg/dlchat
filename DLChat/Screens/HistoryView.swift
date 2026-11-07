import SwiftUI
import UIKit

/// Received messages, the rooms of the current group, and how long messages are kept.
struct HistoryView: View {
    let groups: GroupModel
    let done: () -> Void
    @State private var messages: [StoredMessage] = []
    @State private var query = ""
    @State private var newRoom = ""
    @FocusState private var roomFocused: Bool
    /// exp_undo_delete: a deleted message waits here, hidden, until its Undo toast ends.
    @State private var pending: StoredMessage?
    @State private var pendingTask: Task<Void, Never>?
    @Environment(\.scenePhase) private var scenePhase

    private var shown: [StoredMessage] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        return q.isEmpty ? messages : messages.filter { $0.text.lowercased().contains(q) }
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Keep messages for") {
                    RetentionPicker(groups: groups, changed: reload)
                    .accessibilityIdentifier("retention-picker")
                    Text(groups.retention == .off
                         ? "Nothing is kept, so a repeated message cannot be spotted."
                         : "Older messages are erased from this phone automatically.")
                        .font(.dl(.footnote)).foregroundStyle(Color.dlSoft)
                }
                if let group = groups.activeGroup {
                    Section("Rooms in \(group.name)") {
                        Text("Main").foregroundStyle(Color.dlText)
                        ForEach(group.rooms, id: \.self) { Text($0).foregroundStyle(Color.dlText) }
                        HStack {
                            TextField("New room word", text: $newRoom)
                                .focused($roomFocused).submitLabel(.done)
                                .textInputAutocapitalization(.never).autocorrectionDisabled()
                                .onSubmit(addRoom)
                                .accessibilityIdentifier("room-field")
                            Button("Add", action: addRoom)
                                .disabled(newRoom.trimmingCharacters(in: .whitespaces).isEmpty)
                                .frame(minHeight: DLSize.control)
                        }
                        Text("Only people who use the same room word can read messages sent in a room.")
                            .font(.dl(.footnote)).foregroundStyle(Color.dlSoft)
                    }
                }
                Section("Received") {
                    if shown.isEmpty {
                        Text(messages.isEmpty ? "Nothing received yet. Messages you read on the Receive tab appear here." : "No match.")
                            .font(.dl(.subheadline)).foregroundStyle(Color.dlSoft)
                    }
                    ForEach(shown) { row($0) }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.dlNight)
            .searchable(text: $query, prompt: "Search messages")
            .navigationTitle("Received")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done", action: done) } }
            .scrollDismissesKeyboard(.interactively)
        }
        .overlay(alignment: .bottom) { if let pending { undoToast(pending) } }
        .preferredColorScheme(.dark)
        .task { groups.loadRetention(); reload() }
        .onChange(of: groups.wipes) { _, _ in pendingTask?.cancel(); pending = nil; messages = [] }
        // Never leave a delete half-done: closing History finishes it at once.
        .onDisappear(perform: commitPending)
        // Leaving the app (which also locks it) finishes the delete too, so a later kill cannot bring it back.
        .onChange(of: scenePhase) { _, phase in if phase != .active { commitPending() } }
    }

    private func undoToast(_ m: StoredMessage) -> some View {
        HStack {
            Text("Message deleted").font(.dl(.body)).foregroundStyle(Color.dlText)
            Spacer()
            Button("Undo") { undo() }.font(.dl(.headline)).foregroundStyle(Color.dlGo)
                .frame(minWidth: DLSize.control, minHeight: DLSize.control)
                .accessibilityIdentifier("undo-delete")
        }
        .padding(.horizontal, DLSpace.md)
        .background(Color.dlPanel, in: RoundedRectangle.panel())
        .padding(DLSpace.md)
        .padding(.bottom, 56)  // clear of the search field at the bottom of the sheet
        .transition(.opacity)
    }

    private func undo() {
        pendingTask?.cancel()
        pending = nil
        reload()
        UIAccessibility.post(notification: .announcement, argument: "Message restored")
    }

    private func commitPending() {
        pendingTask?.cancel()
        if let m = pending { groups.deleteMessage(m) }
        pending = nil
    }

    private func row(_ m: StoredMessage) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(m.text).font(.dl(.body, .semibold)).foregroundStyle(Color.dlText)
            Text(detail(m)).font(.dl(.footnote)).foregroundStyle(Color.dlSoft)
            if m.timesHeard > 1 {
                Label("Heard \(m.timesHeard) times", systemImage: "arrow.triangle.2.circlepath")
                    .font(.dl(.footnote, .semibold)).foregroundStyle(Color.dlWarn)
            }
            if let word = m.repairedWord {
                Label("Repaired, word now \"\(word)\"", systemImage: "wrench.and.screwdriver")
                    .font(.dl(.footnote)).foregroundStyle(Color.dlGo)
            }
            if m.duress {
                Label("Sent under pressure", systemImage: "exclamationmark.triangle")
                    .font(.dl(.footnote, .semibold)).foregroundStyle(Color.dlWarn)
            }
        }
        .accessibilityElement(children: .combine)
        .listRowBackground(Color.dlPanel)
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(role: .destructive) { delete(m) } label: { Label("Delete", systemImage: "trash") }
        }
        .contextMenu {
            Button(role: .destructive) { delete(m) } label: { Label("Delete message", systemImage: "trash") }
        }
        .accessibilityAction(named: "Delete message") { delete(m) }
    }

    private func delete(_ m: StoredMessage) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        guard Experiments.isOn(.undoDelete) else {
            groups.deleteMessage(m)
            reload()
            return
        }
        commitPending()
        withAnimation(.easeOut(duration: 0.2)) {
            pending = m
            messages.removeAll { $0.id == m.id }
        }
        UIAccessibility.post(notification: .announcement, argument: "Message deleted. Undo is available for a few seconds.")
        pendingTask = Task {
            // Longer when VoiceOver or Switch Control has to travel to the Undo button.
            let assisted = UIAccessibility.isVoiceOverRunning || UIAccessibility.isSwitchControlRunning
            try? await Task.sleep(for: .seconds(assisted ? 20 : 8))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.2)) { commitPending() }
        }
    }

    private func detail(_ m: StoredMessage) -> String {
        let sent = m.sentAt.formatted(date: .abbreviated, time: .shortened)
        return m.room.isEmpty ? "Sent \(sent)" : "Room \(m.room) · sent \(sent)"
    }

    private func addRoom() {
        guard let group = groups.activeGroup else { return }
        groups.addRoom(newRoom, to: group)
        newRoom = ""
    }

    private func reload() { messages = groups.activeGroupMessages().filter { $0.id != pending?.id } }
}
