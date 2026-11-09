import DLCore
import SwiftUI

/// Makes a picture invite: the group's painted night scene, whose stars hold the phrase, locked with
/// password words the person reads to their friend by voice. The picture can travel any way.
struct PictureInviteView: View {
    let phrase: Phrase
    let name: String
    let done: () -> Void

    @State private var wordCount = 5
    @State private var password = PictureInvite.makePassword()
    @State private var image: CGImage?
    @State private var file: URL?

    var body: some View {
        ZStack {
            Color.dlNight.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: DLSpace.md) {
                    HStack {
                        Text("Picture invite").font(.dl(.title2, .bold)).foregroundStyle(Color.dlText)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer()
                        Button("Close") { Haptics.tap(); done() }.font(.dl(.headline)).foregroundStyle(Color.dlText)
                            .lineLimit(1).fixedSize().frame(minHeight: DLSize.control)
                    }
                    if let image {
                        Image(image, scale: 1, label: Text("A painted night landscape. Its stars hold the locked group phrase."))
                            .resizable().aspectRatio(contentMode: .fit)
                            .clipShape(RoundedRectangle.panel(DLRadius.chip))
                            .accessibilityIdentifier("picture-invite")
                    } else {
                        // Stretching the password takes about half a second.
                        RoundedRectangle.panel(DLRadius.chip).fill(Color.dlPanel)
                            .aspectRatio(CGFloat(PictureInvite.width) / CGFloat(PictureInvite.height), contentMode: .fit)
                            .overlay { ProgressView().tint(Color.dlSoft) }
                            .accessibilityLabel("Painting the picture")
                    }
                    Text("Password: read it to your friend by phone or in person")
                        .font(.dl(.headline)).foregroundStyle(Color.dlText)
                    Picker("Password length", selection: $wordCount) {
                        ForEach(Array(PictureInvite.passwordWordCounts), id: \.self) { Text("\($0) words").tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("password-length")
                    .onChange(of: wordCount) { password = PictureInvite.makePassword(words: wordCount) }
                    // Hidden until held, so a screenshot of this screen carries the picture but not the words.
                    HoldToReveal(title: "Hold to see the password") {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: DLSpace.xs), count: 2), spacing: DLSpace.xs) {
                            // Numbered so the friend types each word into the same numbered box.
                            ForEach(Array(password.enumerated()), id: \.offset) { index, word in
                                HStack(spacing: DLSpace.xs) {
                                    SlotNumber(number: index + 1)
                                    Text(word).font(.dl(.title3, .bold)).foregroundStyle(Color.dlText)
                                        .lineLimit(1).minimumScaleFactor(0.7)
                                    Spacer(minLength: 0)
                                }
                                .padding(.horizontal, DLSpace.sm)
                                .frame(maxWidth: .infinity, minHeight: 56)
                                .background(Color.dlPanel, in: RoundedRectangle.panel(DLRadius.chip))
                            }
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel("Password: \(password.joined(separator: " "))")
                        .accessibilityIdentifier("picture-password")
                    }
                    Text("Read the words in number order, 1 first. Your friend types each one into the box with the same number. Send the picture any way you like. More words is harder to guess. Never put the words in the same message, or in a screenshot with the picture: without them the picture opens nothing, even if Messages or iCloud keeps a copy. A screenshot of the picture works as well as the picture itself. The picture does not say how many words there are. Your friend opens it in DLChat under Join, Open a picture invite.")
                        .font(.dl(.footnote)).foregroundStyle(Color.dlSoft)
                    if let file {
                        ShareLink(item: file) { Text("Share the picture") }
                            .buttonStyle(.dlPrimary).accessibilityIdentifier("share-picture")
                    }
                }
                .padding(DLSpace.lg)
            }
        }
        .task(id: password) {
            image = nil
            if let file { try? FileManager.default.removeItem(at: file); self.file = nil }
            let phrase = phrase, name = name, password = password.joined(separator: " ")
            guard let made = try? await Task.detached(operation: { try PictureInvite.render(phrase: phrase, name: name, password: password) }).value
            else { return }
            // The password changed while this rendered: a newer render owns the picture.
            guard !Task.isCancelled else { return }
            image = made
            let url = FileManager.default.temporaryDirectory.appending(path: "DLChat invite.png")
            if (try? PictureInvite.pngData(made).write(to: url, options: .completeFileProtection)) != nil { file = url }
        }
        // The file is encrypted, but there is no reason to leave it behind.
        .onDisappear { if let file { try? FileManager.default.removeItem(at: file) } }
        .preferredColorScheme(.dark)
    }
}
