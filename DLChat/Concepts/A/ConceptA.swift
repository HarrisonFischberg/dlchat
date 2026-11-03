import SwiftUI

// Direction A, Night Watch: a dim amber instrument for use in the dark.
// Amber keeps night vision; wide bold headings; a checklist read-out you tick off line by line.

private enum P {
    static let bg = Color(red: 0.043, green: 0.035, blue: 0.024)
    static let surface = Color(red: 0.11, green: 0.09, blue: 0.063)
    static let amber = Color(red: 1.0, green: 0.70, blue: 0.28)
    static let text = Color(red: 0.96, green: 0.90, blue: 0.80)
    static let dim = Color(red: 0.76, green: 0.67, blue: 0.52)
    static let alert = Color(red: 1.0, green: 0.42, blue: 0.36)
}

private struct Heading: ViewModifier {
    func body(content: Content) -> some View {
        content.font(.system(.title, design: .default, weight: .heavy).width(.expanded)).foregroundStyle(P.amber)
    }
}

private struct AmberButton: ButtonStyle {
    var filled = true
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.title3, weight: .bold).width(.expanded))
            .foregroundStyle(filled ? P.bg : P.amber)
            .frame(maxWidth: .infinity, minHeight: 60)
            .background(filled ? P.amber : Color.clear, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(P.amber, lineWidth: filled ? 0 : 2))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

struct ConceptA: View {
    let start: Screen?
    @StateObject private var flow = Flow()
    @State private var tab = 0
    @State private var reading = false

    init(start: Screen?) { self.start = start }

    var body: some View {
        TabView(selection: $tab) {
            ComposeA(flow: flow, reading: $reading)
                .tabItem { Label("Send", systemImage: "waveform") }.tag(0)
            DecodeA()
                .tabItem { Label("Receive", systemImage: "ear") }.tag(1)
            CreateA()
                .tabItem { Label("Group", systemImage: "person.3") }.tag(2)
        }
        .tint(P.amber)
        .preferredColorScheme(.dark)
        .fullScreenCover(isPresented: $reading) { ReadoutA(flow: flow, done: { reading = false }) }
        .onAppear {
            switch start {
            case .decode: tab = 1
            case .create: tab = 2
            case .readout: reading = true
            default: break
            }
        }
    }
}

private struct ComposeA: View {
    @ObservedObject var flow: Flow
    @Binding var reading: Bool
    @FocusState private var focused: Bool

    var body: some View {
        ZStack {
            P.bg.ignoresSafeArea().onTapGesture { focused = false }
            VStack(alignment: .leading, spacing: 16) {
                Text("Maple Street").modifier(Heading())
                Text("Say it out loud, in words only this group can read.")
                    .font(.body).foregroundStyle(P.dim)
                TextField("Message", text: $flow.text, axis: .vertical)
                    .focused($focused)
                    .submitLabel(.done)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.title3).foregroundStyle(P.text)
                    .padding(16).frame(minHeight: 120, alignment: .topLeading)
                    .background(P.surface, in: RoundedRectangle(cornerRadius: 14))
                HStack {
                    Text("\(flow.count) words to say").font(.headline).foregroundStyle(P.amber).monospacedDigit()
                    Spacer()
                    Text("about \(max(1, flow.count / 2)) sec at radio pace").font(.subheadline).foregroundStyle(P.dim)
                }
                Spacer()
                Button("Read it out") { focused = false; reading = true }
                    .buttonStyle(AmberButton())
                    .disabled(flow.count == 0)
                Button("Play as tones") {}.buttonStyle(AmberButton(filled: false))
            }
            .padding(20)
        }
    }
}

private struct ReadoutA: View {
    @ObservedObject var flow: Flow
    let done: () -> Void
    @State private var current = 0

    var body: some View {
        let lines = flow.words.chunked(3)
        ZStack {
            P.bg.ignoresSafeArea()
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Line \(current + 1) of \(lines.count)").font(.headline).foregroundStyle(P.dim).monospacedDigit()
                    Spacer()
                    Button("Done", action: done).font(.headline).foregroundStyle(P.amber).frame(minWidth: 44, minHeight: 44)
                }
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(lines.indices, id: \.self) { i in
                                Button { current = min(i + 1, lines.count - 1) } label: {
                                    HStack {
                                        Text(lines[i].joined(separator: "  "))
                                            .font(.system(.title, weight: i == current ? .heavy : .semibold).width(.expanded))
                                            .foregroundStyle(i < current ? P.dim.opacity(0.55) : (i == current ? P.amber : P.text))
                                            .strikethrough(i < current, color: P.dim.opacity(0.4))
                                        Spacer(minLength: 0)
                                    }
                                    .padding(.vertical, 14).padding(.horizontal, 16)
                                    .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
                                    .background(i == current ? P.surface : .clear, in: RoundedRectangle(cornerRadius: 14))
                                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(i == current ? P.amber : .clear, lineWidth: 2))
                                }
                                .id(i)
                                .accessibilityLabel("Line \(i + 1): \(lines[i].joined(separator: ", "))")
                            }
                        }
                    }
                    .onChange(of: current) { _, n in withAnimation(.snappy(duration: 0.25)) { proxy.scrollTo(n, anchor: .center) } }
                }
                Button(current >= lines.count - 1 ? "Finished" : "Next line") {
                    if current >= lines.count - 1 { done() } else { current += 1 }
                }
                .buttonStyle(AmberButton())
                Text("Tap any line or Next as you finish saying it.").font(.footnote).foregroundStyle(P.dim)
            }
            .padding(20)
        }
        .onAppear { current = Launch().screen == .readout ? 2 : 0 }
    }
}

private struct DecodeA: View {
    var body: some View {
        let words = Mock.receivedWords
        ZStack {
            P.bg.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Receive").modifier(Heading())
                    Text("Type the words as you hear them. Type ? for one you missed.")
                        .font(.body).foregroundStyle(P.dim)
                    VStack(alignment: .leading, spacing: 8) {
                        Label("1 word repaired: harbor", systemImage: "wrench.and.screwdriver")
                            .font(.subheadline.weight(.semibold)).foregroundStyle(P.amber)
                        Text(Mock.receivedPlain).font(.title2.weight(.semibold)).foregroundStyle(P.text)
                        Text("Sent 2 h ago by someone holding this group's phrase").font(.subheadline).foregroundStyle(P.dim)
                    }
                    .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                    .background(P.surface, in: RoundedRectangle(cornerRadius: 14))
                    FlowWords(words: words, missing: Mock.missingIndex)
                    HStack(spacing: 12) {
                        Button("Scan QR") {}.buttonStyle(AmberButton(filled: false))
                        Button("Listen") {}.buttonStyle(AmberButton(filled: false))
                    }
                }
                .padding(20)
            }
        }
    }
}

private struct FlowWords: View {
    let words: [String]; let missing: Int
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 92), spacing: 8)], alignment: .leading, spacing: 8) {
            ForEach(words.indices, id: \.self) { i in
                Text(i == missing ? "?" : words[i])
                    .font(.callout.weight(.semibold)).foregroundStyle(i == missing ? P.alert : P.text)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(P.surface, in: RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(i == missing ? P.alert : .clear, lineWidth: 2))
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(words.count) words entered, word \(missing + 1) missing")
    }
}

private struct CreateA: View {
    var body: some View {
        ZStack {
            P.bg.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("New group").modifier(Heading())
                    Text("Share these 15 words in person, never on the radio. Sample words only.")
                        .font(.body).foregroundStyle(P.dim)
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(Array(Mock.phrase.chunked(3).enumerated()), id: \.offset) { n, row in
                            HStack(spacing: 8) {
                                Text("\(n * 3 + 1)").font(.footnote).foregroundStyle(P.dim).frame(width: 24, alignment: .trailing).monospacedDigit()
                                ForEach(row, id: \.self) { w in
                                    Text(w).font(.title3.weight(.bold)).foregroundStyle(P.text)
                                        .frame(maxWidth: .infinity, minHeight: 52).background(P.surface, in: RoundedRectangle(cornerRadius: 10))
                                }
                            }
                        }
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Safety words").font(.subheadline).foregroundStyle(P.dim)
                        Text(Mock.safety.joined(separator: "  ")).font(.title2.weight(.heavy).width(.expanded)).foregroundStyle(P.amber)
                        Text("Everyone's phone should show the same three.").font(.footnote).foregroundStyle(P.dim)
                    }
                    Button("Show as QR") {}.buttonStyle(AmberButton(filled: false))
                    Button("Hold to wipe everything") {}.buttonStyle(AmberButton(filled: false)).foregroundStyle(P.alert)
                }
                .padding(20)
            }
        }
    }
}
