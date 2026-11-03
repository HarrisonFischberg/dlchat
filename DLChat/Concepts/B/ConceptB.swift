import SwiftUI

// Direction B, Logbook: daylight paper, serif type, ink blue. A ledger of what the group said,
// with the read-out set like a printed strip you read left to right.

private enum P {
    static let paper = Color(red: 0.957, green: 0.929, blue: 0.878)
    static let card = Color(red: 0.99, green: 0.975, blue: 0.94)
    static let ink = Color(red: 0.106, green: 0.102, blue: 0.09)
    static let blue = Color(red: 0.12, green: 0.23, blue: 0.41)
    static let rule = Color(red: 0.78, green: 0.72, blue: 0.62)
    static let red = Color(red: 0.64, green: 0.20, blue: 0.16)
    static let soft = Color(red: 0.33, green: 0.31, blue: 0.27)
}

private extension Font {
    static func serif(_ style: Font.TextStyle, _ weight: Font.Weight = .regular) -> Font {
        .system(style, design: .serif, weight: weight)
    }
}

private struct InkButton: ButtonStyle {
    var filled = true
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.serif(.title3, .semibold))
            .foregroundStyle(filled ? P.paper : P.blue)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(filled ? P.blue : Color.clear, in: RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(P.blue, lineWidth: filled ? 0 : 1.5))
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}

struct ConceptB: View {
    let start: Screen?
    @StateObject private var flow = Flow()
    @State private var path: [Screen] = []

    var body: some View {
        NavigationStack(path: $path) {
            LogB(path: $path)
                .navigationDestination(for: Screen.self) { s in
                    switch s {
                    case .create: CreateB()
                    case .compose: ComposeB(flow: flow, path: $path)
                    case .readout: ReadoutB(flow: flow)
                    case .decode: DecodeB()
                    }
                }
        }
        .tint(P.blue)
        .preferredColorScheme(.light)
        .onAppear {
            guard let start else { return }
            path = start == .readout ? [.compose, .readout] : [start]
        }
    }
}

private struct LogB: View {
    @Binding var path: [Screen]
    var body: some View {
        ZStack {
            P.paper.ignoresSafeArea()
            VStack(spacing: 0) {
                List {
                    ForEach(Mock.log) { e in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(e.who).font(.serif(.subheadline, .bold)).foregroundStyle(e.mine ? P.blue : P.ink)
                                Spacer()
                                Text(e.when).font(.serif(.subheadline)).foregroundStyle(P.soft).monospacedDigit()
                            }
                            Text(e.text).font(.serif(.title3)).foregroundStyle(P.ink)
                        }
                        .padding(.vertical, 6)
                        .listRowBackground(P.paper)
                        .listRowSeparatorTint(P.rule)
                        .accessibilityElement(children: .combine)
                    }
                }
                .listStyle(.plain).scrollContentBackground(.hidden)
                VStack(spacing: 10) {
                    Button("Write a message") { path.append(.compose) }.buttonStyle(InkButton())
                    Button("Enter words you heard") { path.append(.decode) }.buttonStyle(InkButton(filled: false))
                }
                .padding(16).background(P.paper)
            }
        }
        .navigationTitle(Mock.groupName)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { path.append(.create) } label: { Label("New group", systemImage: "plus") }
            }
        }
    }
}

private struct ComposeB: View {
    @ObservedObject var flow: Flow
    @Binding var path: [Screen]
    @FocusState private var focused: Bool

    var body: some View {
        ZStack {
            P.paper.ignoresSafeArea().onTapGesture { focused = false }
            VStack(alignment: .leading, spacing: 16) {
                TextField("What do you need to say?", text: $flow.text, axis: .vertical)
                    .focused($focused).submitLabel(.done)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .font(.serif(.title2)).foregroundStyle(P.ink)
                    .padding(16).frame(minHeight: 140, alignment: .topLeading)
                    .background(P.card, in: RoundedRectangle(cornerRadius: 6))
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(P.rule, lineWidth: 1))
                Text("\(flow.count) words").font(.serif(.title, .bold)).foregroundStyle(P.blue).monospacedDigit()
                + Text("  to say aloud").font(.serif(.body)).foregroundStyle(P.soft)
                Text("Longer messages take longer on air. Short and plain is best.")
                    .font(.serif(.subheadline)).foregroundStyle(P.soft)
                Spacer()
                Button("Set it in type") { focused = false; path.append(.readout) }
                    .buttonStyle(InkButton()).disabled(flow.count == 0)
                HStack(spacing: 10) {
                    Button("Tones") {}.buttonStyle(InkButton(filled: false))
                    Button("QR") {}.buttonStyle(InkButton(filled: false))
                }
            }
            .padding(16)
        }
        .navigationTitle("New message").navigationBarTitleDisplayMode(.inline)
    }
}

private struct ReadoutB: View {
    @ObservedObject var flow: Flow
    var body: some View {
        let rows = flow.words.chunked(4)
        ZStack {
            P.paper.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Read each line, then pause.").font(.serif(.subheadline)).foregroundStyle(P.soft).padding(.bottom, 12)
                    ForEach(rows.indices, id: \.self) { i in
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Text("\(i + 1)").font(.serif(.footnote)).foregroundStyle(P.soft).frame(width: 22, alignment: .trailing).monospacedDigit()
                            Text(rows[i].joined(separator: "   "))
                                .font(.serif(.title2, .semibold)).foregroundStyle(P.ink)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(.vertical, 14)
                        .overlay(alignment: .bottom) { Rectangle().fill(P.rule).frame(height: 1) }
                        .accessibilityElement(children: .combine)
                    }
                    Text("End of message. Say \"over\".").font(.serif(.body, .semibold)).foregroundStyle(P.blue).padding(.top, 16)
                }
                .padding(16)
            }
        }
        .navigationTitle("\(flow.count) words").navigationBarTitleDisplayMode(.inline)
    }
}

private struct DecodeB: View {
    var body: some View {
        let words = Mock.receivedWords
        ZStack {
            P.paper.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Words as heard").font(.serif(.headline)).foregroundStyle(P.soft)
                    Text(words.indices.map { $0 == Mock.missingIndex ? "?" : words[$0] }.joined(separator: " "))
                        .font(.serif(.title3)).foregroundStyle(P.ink)
                        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                        .background(P.card, in: RoundedRectangle(cornerRadius: 6))
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(P.rule, lineWidth: 1))
                    Text("Reads as").font(.serif(.headline)).foregroundStyle(P.soft)
                    Text(Mock.receivedPlain).font(.serif(.title, .bold)).foregroundStyle(P.ink)
                    Text("One word was repaired: harbor. Sent 2 hours ago.")
                        .font(.serif(.subheadline)).foregroundStyle(P.red)
                    Button("Scan a QR instead") {}.buttonStyle(InkButton(filled: false))
                }
                .padding(16)
            }
        }
        .navigationTitle("Enter words").navigationBarTitleDisplayMode(.inline)
    }
}

private struct CreateB: View {
    var body: some View {
        ZStack {
            P.paper.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Fifteen words, shared in person. Never over the radio. Sample words only.")
                        .font(.serif(.body)).foregroundStyle(P.soft)
                    Text(Mock.phrase.chunked(3).map { $0.joined(separator: "  ") }.joined(separator: "\n"))
                        .font(.serif(.title2, .semibold)).foregroundStyle(P.ink).lineSpacing(10)
                        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                        .background(P.card, in: RoundedRectangle(cornerRadius: 6))
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(P.rule, lineWidth: 1))
                    Text("Check together").font(.serif(.headline)).foregroundStyle(P.soft)
                    Text(Mock.safety.joined(separator: "  ")).font(.serif(.title, .bold)).foregroundStyle(P.blue)
                    Text("Every phone should show these same three words.").font(.serif(.subheadline)).foregroundStyle(P.soft)
                    Button("Show as QR") {}.buttonStyle(InkButton(filled: false))
                    Button("Hold to wipe everything") {}.buttonStyle(InkButton(filled: false)).foregroundStyle(P.red)
                }
                .padding(16)
            }
        }
        .navigationTitle("New group").navigationBarTitleDisplayMode(.inline)
    }
}
