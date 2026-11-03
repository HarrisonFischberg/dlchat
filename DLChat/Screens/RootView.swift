import SwiftUI
import UIKit

struct RootView: View {
    let start: Screen?
    @State private var groups: GroupModel
    @State private var compose: ComposeModel
    @State private var mode = 0
    @State private var reading = false
    @State private var creating = false
    @State private var keyboardUp = false
    @Environment(\.scenePhase) private var scenePhase

    init(start: Screen?) {
        self.start = start
        let model = GroupModel.make()
        _groups = State(initialValue: model)
        _compose = State(initialValue: ComposeModel(groups: model))
    }

    private func showWords() {
        if compose.prepareWords() { reading = true }
    }

    var body: some View {
        ZStack {
            Color.dlNight.ignoresSafeArea()
            VStack(spacing: 0) {
                HStack {
                    GroupPill(name: groups.groups.first?.name ?? "New group") { creating = true }
                    Spacer()
                }
                .padding(.horizontal, DLSpace.md).padding(.top, DLSpace.xs)

                if mode == 0 { SendView(compose: compose, show: showWords) } else { ReceiveView() }

                // Hidden while typing: with the keyboard up the field and suggestions need the room.
                if !keyboardUp { ModeSwitch(mode: $mode, labels: ["Send", "Receive"]).padding(DLSpace.md) }
            }
        }
        .tint(Color.dlGo)
        .preferredColorScheme(.dark)
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in keyboardUp = true }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in keyboardUp = false }
        .fullScreenCover(isPresented: $reading) { TeleprompterView(words: compose.words) { reading = false } }
        .sheet(isPresented: $creating) { GroupSetupView(model: groups) { creating = false } }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { compose.flush() }
        }
        .onChange(of: groups.groups) { _, _ in compose.syncGroup() }
        .task {
            #if DEBUG
            await groups.seedDemoIfNeeded()
            #endif
            compose.syncGroup()
            switch start {
            case .decode: mode = 1
            case .readout: showWords()
            case .create: creating = true
            default: break
            }
        }
    }
}

private struct SendView: View {
    let compose: ComposeModel
    let show: () -> Void
    @FocusState private var focused: Bool
    @ScaledMetric(relativeTo: .largeTitle) private var countSize = 56

    var body: some View {
        VStack(spacing: DLSpace.md) {
            TextField("Type your message", text: Bindable(compose).text, axis: .vertical)
                .focused($focused).submitLabel(.done)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .dlField(focused: focused, minHeight: 140)
            HStack(alignment: .firstTextBaseline) {
                Text("\(compose.count)").font(.system(size: countSize, weight: .bold, design: .rounded))
                    .foregroundStyle(Color.dlText).monospacedDigit()
                Text("words to say").font(.dl(.title3)).foregroundStyle(Color.dlSoft).fixedSize(horizontal: false, vertical: true)
                Spacer()
            }
            .accessibilityElement(children: .combine)
            if let note = compose.problem ?? (compose.group == nil ? "Create or join a group first (top left)." : nil) {
                Text(note).font(.dl(.subheadline)).foregroundStyle(Color.dlSoft).frame(maxWidth: .infinity, alignment: .leading)
            }
            Spacer(minLength: 0)
            Button("Show the words") { focused = false; show() }
                .buttonStyle(.dlPrimary).disabled(compose.count == 0 || compose.group == nil)
            ButtonPair {
                Button("Play as sound") {}.buttonStyle(.dlSecondary)
            } second: {
                Button("Show QR code") {}.buttonStyle(.dlSecondary)
            }
        }
        .padding(.horizontal, DLSpace.md).padding(.top, DLSpace.xs)
        .contentShape(Rectangle()).onTapGesture { focused = false }
    }
}

private struct TeleprompterView: View {
    let words: [String]
    let done: () -> Void
    @State private var step = 0
    @ScaledMetric(relativeTo: .largeTitle) private var wordSize = 54

    var body: some View {
        let groups = words.chunked(3)
        let i = min(step, groups.count - 1)
        ZStack {
            Color.dlNight.ignoresSafeArea()
            VStack(spacing: DLSpace.lg) {
                HStack {
                    ProgressView(value: Double(i + 1), total: Double(groups.count)).tint(Color.dlGo)
                        .accessibilityLabel("Progress")
                    Text("\(i + 1)/\(groups.count)").font(.dl(.headline)).foregroundStyle(Color.dlSoft).monospacedDigit()
                    Button("Close", action: done).font(.headline).foregroundStyle(Color.dlText)
                        .lineLimit(1).fixedSize().frame(minHeight: DLSize.control)
                }
                Spacer(minLength: 0)
                VStack(spacing: DLSpace.lg) {
                    ForEach(Array(groups[i].enumerated()), id: \.offset) { _, w in
                        Text(w).font(.system(size: wordSize, weight: .bold, design: .rounded))
                            .minimumScaleFactor(0.5).lineLimit(1).foregroundStyle(Color.dlText)
                    }
                }
                .id(i)
                .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .opacity))
                .accessibilityElement(children: .combine)
                Spacer(minLength: 0)
                HStack(spacing: DLSpace.sm) {
                    Button("Back") { withAnimation(.snappy(duration: 0.25)) { step = max(0, i - 1) } }
                        .buttonStyle(.dlSecondary).frame(maxWidth: 140).disabled(i == 0)
                    Button(i == groups.count - 1 ? "Say \"over\"" : "Next") {
                        if i == groups.count - 1 { done() } else { withAnimation(.snappy(duration: 0.25)) { step = i + 1 } }
                    }
                    .buttonStyle(.dlPrimary)
                }
            }
            .padding(DLSpace.md)
        }
        .onAppear { step = Launch().screen == .readout ? 2 : 0 }
    }
}

/// Receive: result on top, a real entry field with suggestions, and the words typed so far.
private struct ReceiveView: View {
    @State private var entered = Mock.receivedWords.enumerated().map { $0.offset == Mock.missingIndex ? "?" : $0.element }
    @State private var typed = ""
    @FocusState private var focused: Bool

    private var complete: Bool { entered.count >= Mock.receivedWords.count }
    private var suggestions: [String] {
        let p = typed.lowercased()
        return p.isEmpty ? [] : Array(Mock.sampleWords.filter { $0.hasPrefix(p) }.prefix(6))
    }

    private func add(_ w: String) {
        let t = w.trimmingCharacters(in: .whitespaces).lowercased()
        guard !t.isEmpty else { return }
        entered.append(t); typed = ""
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DLSpace.md) {
                result
                if !focused {
                    ButtonPair {
                        Button("Listen") {}.buttonStyle(.dlSecondary)
                    } second: {
                        Button("Scan QR") {}.buttonStyle(.dlSecondary)
                    }
                }
                TextField("Type a word you heard", text: $typed)
                    .focused($focused).submitLabel(.next)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .onSubmit { add(typed); focused = true }
                    .dlField(focused: focused)
                if !suggestions.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: DLSpace.xs) {
                            ForEach(suggestions, id: \.self) { s in
                                Button { add(s); focused = true } label: {
                                    Text(s).font(.dl(.headline)).foregroundStyle(Color.dlText)
                                        .padding(.horizontal, DLSpace.md).frame(minHeight: DLSize.control)
                                        .background(Color.dlPanel, in: Capsule())
                                }
                            }
                        }
                    }
                }
                ButtonPair {
                    Button("Missed one: add ?") { add("?") }.buttonStyle(.dlSecondary)
                } second: {
                    Button("Undo") { _ = entered.popLast() }.buttonStyle(.dlSecondary).disabled(entered.isEmpty)
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: DLSpace.xs)], spacing: DLSpace.xs) {
                    ForEach(entered.indices, id: \.self) { i in WordChip(word: entered[i], missing: entered[i] == "?") }
                }
                .accessibilityElement(children: .contain)
            }
            .padding(DLSpace.md)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    @ViewBuilder private var result: some View {
        VStack(alignment: .leading, spacing: DLSpace.xs) {
            if focused {
                Text("\(entered.count) words so far").font(.dl(.headline)).foregroundStyle(Color.dlSoft)
            } else if complete {
                Text(Mock.receivedPlain).font(.dl(.title, .bold)).foregroundStyle(Color.dlText)
                Label("1 word repaired: harbor", systemImage: "checkmark.seal").font(.dl(.subheadline, .semibold)).foregroundStyle(Color.dlGo)
                Text("Sent 2 h ago").font(.dl(.subheadline)).foregroundStyle(Color.dlSoft)
            } else {
                Text("\(entered.count) words so far").font(.dl(.title2, .bold)).foregroundStyle(Color.dlText)
                Text("Keep typing. The message appears when it can be read.").font(.dl(.subheadline)).foregroundStyle(Color.dlSoft)
            }
        }
        .padding(focused ? DLSpace.sm : 18).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.dlPanel, in: RoundedRectangle.panel())
        .accessibilityElement(children: .combine)
    }
}
