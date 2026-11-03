import SwiftUI

// Direction C, Console: one giant action, built for gloves. A Send/Receive switch at the bottom,
// and a teleprompter that shows one group of words at a time, filling the screen.

private enum P {
    static let bg = Color(red: 0.067, green: 0.086, blue: 0.11)
    static let panel = Color(red: 0.11, green: 0.14, blue: 0.18)
    static let line = Color(red: 0.22, green: 0.27, blue: 0.33)
    static let text = Color(red: 0.93, green: 0.95, blue: 0.97)
    static let soft = Color(red: 0.64, green: 0.70, blue: 0.77)
    static let go = Color(red: 0.25, green: 0.84, blue: 0.52)
    static let warn = Color(red: 1.0, green: 0.45, blue: 0.40)
}

private struct BigButton: ButtonStyle {
    var tone: Color = P.go
    var filled = true
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.title2, design: .rounded, weight: .bold))
            .foregroundStyle(filled ? P.bg : tone)
            .frame(maxWidth: .infinity, minHeight: 72)
            .background(filled ? tone : P.panel, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(duration: 0.2), value: configuration.isPressed)
    }
}

struct ConceptC: View {
    let start: Screen?
    @StateObject private var flow = Flow()
    @State private var mode = 0
    @State private var reading = false
    @State private var creating = false

    var body: some View {
        ZStack {
            P.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                HStack {
                    Button { creating = true } label: {
                        Label(Mock.groupName, systemImage: "lock.fill").font(.system(.headline, design: .rounded))
                            .foregroundStyle(P.text).padding(.horizontal, 16).frame(minHeight: 48)
                            .background(P.panel, in: Capsule())
                    }
                    Spacer()
                }
                .padding(.horizontal, 16).padding(.top, 8)

                if mode == 0 { SendC(flow: flow, reading: $reading) } else { ReceiveC() }

                Picker("Mode", selection: $mode) {
                    Text("Send").tag(0); Text("Receive").tag(1)
                }
                .pickerStyle(.segmented).frame(height: 56).padding(16)
            }
        }
        .tint(P.go)
        .preferredColorScheme(.dark)
        .fullScreenCover(isPresented: $reading) { PromptC(flow: flow) { reading = false } }
        .sheet(isPresented: $creating) { CreateC().presentationDetents([.large]) }
        .onAppear {
            switch start {
            case .decode: mode = 1
            case .readout: reading = true
            case .create: creating = true
            default: break
            }
        }
    }
}

private struct SendC: View {
    @ObservedObject var flow: Flow
    @Binding var reading: Bool
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 16) {
            TextField("Type your message", text: $flow.text, axis: .vertical)
                .focused($focused).submitLabel(.done)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .font(.system(.title2, design: .rounded)).foregroundStyle(P.text)
                .padding(18).frame(minHeight: 140, alignment: .topLeading)
                .background(P.panel, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            HStack(alignment: .firstTextBaseline) {
                Text("\(flow.count)").font(.system(size: 56, weight: .bold, design: .rounded)).foregroundStyle(P.go).monospacedDigit()
                Text("words to say").font(.system(.title3, design: .rounded)).foregroundStyle(P.soft)
                Spacer()
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
            Button("SAY IT") { focused = false; reading = true }
                .buttonStyle(BigButton()).disabled(flow.count == 0)
            HStack(spacing: 12) {
                Button("Tones") {}.buttonStyle(BigButton(filled: false))
                Button("QR") {}.buttonStyle(BigButton(filled: false))
            }
        }
        .padding(.horizontal, 16).padding(.top, 8)
        .contentShape(Rectangle()).onTapGesture { focused = false }
    }
}

private struct PromptC: View {
    @ObservedObject var flow: Flow
    let done: () -> Void
    @State private var step = 0

    var body: some View {
        let groups = flow.words.chunked(3)
        let i = min(step, groups.count - 1)
        ZStack {
            P.bg.ignoresSafeArea()
            VStack(spacing: 24) {
                HStack {
                    ProgressView(value: Double(i + 1), total: Double(groups.count)).tint(P.go)
                    Text("\(i + 1)/\(groups.count)").font(.system(.headline, design: .rounded)).foregroundStyle(P.soft).monospacedDigit()
                    Button("Close", action: done).font(.headline).foregroundStyle(P.text).frame(minWidth: 60, minHeight: 48)
                }
                Spacer(minLength: 0)
                VStack(spacing: 20) {
                    ForEach(groups[i], id: \.self) { w in
                        Text(w).font(.system(size: 54, weight: .bold, design: .rounded)).minimumScaleFactor(0.5).foregroundStyle(P.text)
                    }
                }
                .id(i).transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .opacity))
                .accessibilityElement(children: .combine)
                Spacer(minLength: 0)
                HStack(spacing: 12) {
                    Button("Back") { withAnimation(.snappy(duration: 0.25)) { step = max(0, i - 1) } }
                        .buttonStyle(BigButton(tone: P.soft, filled: false)).frame(width: 130).disabled(i == 0)
                    Button(i == groups.count - 1 ? "Say \"over\"" : "Next") {
                        if i == groups.count - 1 { done() } else { withAnimation(.snappy(duration: 0.25)) { step = i + 1 } }
                    }
                    .buttonStyle(BigButton())
                }
            }
            .padding(16)
        }
        .contentShape(Rectangle())
        .onAppear { step = Launch().screen == .readout ? 2 : 0 }
    }
}

private struct ReceiveC: View {
    var body: some View {
        let words = Mock.receivedWords
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Type each word you hear").font(.system(.title3, design: .rounded)).foregroundStyle(P.soft)
                VStack(alignment: .leading, spacing: 8) {
                    Text(Mock.receivedPlain).font(.system(.title, design: .rounded, weight: .bold)).foregroundStyle(P.text)
                    Label("1 word repaired: harbor", systemImage: "checkmark.seal").font(.subheadline.weight(.semibold)).foregroundStyle(P.go)
                    Text("Sent 2 h ago").font(.subheadline).foregroundStyle(P.soft)
                }
                .padding(18).frame(maxWidth: .infinity, alignment: .leading)
                .background(P.panel, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: 8)], spacing: 8) {
                    ForEach(words.indices, id: \.self) { i in
                        Text(i == Mock.missingIndex ? "?" : words[i])
                            .font(.system(.callout, design: .rounded, weight: .semibold))
                            .foregroundStyle(i == Mock.missingIndex ? P.warn : P.text)
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(P.panel, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(i == Mock.missingIndex ? P.warn : .clear, lineWidth: 2))
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("\(words.count) words entered, word \(Mock.missingIndex + 1) missing")
                HStack(spacing: 12) {
                    Button("Listen") {}.buttonStyle(BigButton(filled: false))
                    Button("Scan") {}.buttonStyle(BigButton(filled: false))
                }
            }
            .padding(16)
        }
    }
}

private struct CreateC: View {
    var body: some View {
        ZStack {
            P.bg.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("New group").font(.system(.largeTitle, design: .rounded, weight: .bold)).foregroundStyle(P.text)
                    Text("Share these 15 words in person, never over the radio. Sample words only.")
                        .font(.system(.body, design: .rounded)).foregroundStyle(P.soft)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                        ForEach(Array(Mock.phrase.enumerated()), id: \.offset) { n, w in
                            VStack(spacing: 2) {
                                Text("\(n + 1)").font(.caption2).foregroundStyle(P.soft).monospacedDigit()
                                Text(w).font(.system(.headline, design: .rounded, weight: .bold)).foregroundStyle(P.text).minimumScaleFactor(0.7)
                            }
                            .frame(maxWidth: .infinity, minHeight: 64)
                            .background(P.panel, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                    }
                    HStack {
                        Image(systemName: "checkmark.shield").foregroundStyle(P.go)
                        VStack(alignment: .leading) {
                            Text(Mock.safety.joined(separator: " · ")).font(.system(.title3, design: .rounded, weight: .bold)).foregroundStyle(P.text)
                            Text("Safety words: everyone should match").font(.footnote).foregroundStyle(P.soft)
                        }
                    }
                    Button("Show as QR") {}.buttonStyle(BigButton(tone: P.go, filled: false))
                    Button("Hold to wipe everything") {}.buttonStyle(BigButton(tone: P.warn, filled: false))
                }
                .padding(20)
            }
        }
        .preferredColorScheme(.dark)
    }
}
