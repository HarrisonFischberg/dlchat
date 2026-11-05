import SwiftUI

/// Retention, export, wipe, practice, radio rules and the documents. PIN lives in the Safety sheet.
struct SettingsView: View {
    let groups: GroupModel
    let wipe: () -> Bool
    let done: () -> Void
    @State private var practicing = Launch().screen == .practice
    @State private var showingRules = Launch().screen == .radio
    @State private var document: SettingsText.Document?
    @State private var exported = ""

    var body: some View {
        ZStack {
            Color.dlNight.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: DLSpace.md) {
                    HStack {
                        Text("Settings").font(.dl(.title2, .semibold)).foregroundStyle(Color.dlText)
                        Spacer()
                        Button("Done", action: done).font(.dl(.headline)).foregroundStyle(Color.dlText)
                            .frame(minWidth: DLSize.control, minHeight: DLSize.control)
                    }

                    heading("What is protected")
                    bullets(SettingsText.protectedList)
                    heading("What is not")
                    bullets(SettingsText.notProtectedList)

                    heading("Keep messages for")
                    Picker("Keep messages for", selection: Binding(get: { groups.retention }, set: { groups.setRetention($0) })) {
                        ForEach(Retention.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.menu).frame(minHeight: DLSize.control)
                    .accessibilityIdentifier("settings-retention")
                    note(groups.retention == .off
                         ? "Nothing is kept, so a repeated message cannot be spotted."
                         : "Older messages are erased from this phone automatically.")

                    heading("Export")
                    note(SettingsText.exportNote)
                    if exported.isEmpty {
                        Text("No received messages to export.").font(.dl(.body)).foregroundStyle(Color.dlText)
                            .accessibilityIdentifier("settings-export-empty")
                    } else {
                        ShareLink(item: exported) { Text("Export as text") }
                            .buttonStyle(.dlSecondary).accessibilityIdentifier("settings-export")
                    }

                    heading("Practice and radio rules")
                    note("Try sending and receiving without a radio, or read the radio rules notice again.")
                    Button("Practice drill") { practicing = true }
                        .buttonStyle(.dlSecondary).accessibilityIdentifier("practice-open")
                    Button("Radio rules") { showingRules = true }
                        .buttonStyle(.dlSecondary).accessibilityIdentifier("radio-rules-open")

                    heading("Wipe")
                    HoldToWipeButton { let ok = wipe(); if ok { done() }; return ok }
                    note(SettingsText.deletionNote)

                    heading("Documents")
                    ForEach(SettingsText.documents) { doc in
                        Button(doc.title) { document = doc }
                            .buttonStyle(.dlSecondary).accessibilityIdentifier("settings-doc-\(doc.id)")
                    }
                }
                .padding(DLSpace.md)
            }
        }
        .preferredColorScheme(.dark)
        .tint(Color.dlGo)
        .task { groups.loadRetention(); refreshExport() }
        .sheet(isPresented: $practicing) { PracticeView { practicing = false } }
        .sheet(isPresented: $showingRules) { RadioNoticeView { showingRules = false } }
        .sheet(item: $document) { DocumentView(document: $0) { document = nil } }
    }

    private func refreshExport() {
        let names = Dictionary(uniqueKeysWithValues: groups.groups.map { ($0.id, $0.name) })
        exported = MessageExport.text(messages: groups.messages(), groupNames: names)
    }

    private func heading(_ text: String) -> some View {
        Text(text).font(.dl(.title3, .semibold)).foregroundStyle(Color.dlText).padding(.top, DLSpace.sm)
            .accessibilityAddTraits(.isHeader)
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.dl(.subheadline)).foregroundStyle(Color.dlSoft)
    }

    private func bullets(_ items: [String]) -> some View {
        VStack(alignment: .leading, spacing: DLSpace.xs) {
            ForEach(items, id: \.self) { item in
                Text("• " + item).font(.dl(.body)).foregroundStyle(Color.dlText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

struct DocumentView: View {
    let document: SettingsText.Document
    let done: () -> Void

    var body: some View {
        ZStack {
            Color.dlNight.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: DLSpace.md) {
                    HStack {
                        Text(document.title).font(.dl(.title2, .semibold)).foregroundStyle(Color.dlText)
                            .accessibilityAddTraits(.isHeader)
                        Spacer()
                        Button("Done", action: done).font(.dl(.headline)).foregroundStyle(Color.dlText)
                            .frame(minWidth: DLSize.control, minHeight: DLSize.control)
                    }
                    ForEach(document.paragraphs, id: \.self) {
                        Text($0).font(.dl(.body)).foregroundStyle(Color.dlText).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(DLSpace.md)
            }
        }
        .preferredColorScheme(.dark)
    }
}

/// The gear button that opens `SettingsView`.
struct SettingsButton: View {
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: "gearshape").font(.dl(.title3, .semibold)).foregroundStyle(Color.dlText)
                .frame(width: DLSize.control, height: DLSize.control)
                .background(Color.dlPanel, in: Circle())
        }
        .accessibilityLabel("Settings")
        .accessibilityIdentifier("settings-button")
    }
}
