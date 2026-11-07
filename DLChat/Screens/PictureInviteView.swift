import DLCore
import SwiftUI

/// Makes a picture invite: the group's painted scene in a mosaic frame that holds the phrase, locked
/// with four words the person reads to their friend by voice. The picture can travel any way.
struct PictureInviteView: View {
    let phrase: Phrase
    let name: String
    let done: () -> Void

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
                        Button("Close", action: done).font(.dl(.headline)).foregroundStyle(Color.dlText)
                            .lineLimit(1).fixedSize().frame(minHeight: DLSize.control)
                    }
                    if let image {
                        Image(image, scale: 1, label: Text("A painted landscape in a patterned frame. The frame holds the locked group phrase."))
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
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: DLSpace.xs), count: 2), spacing: DLSpace.xs) {
                        ForEach(Array(password.enumerated()), id: \.offset) { _, word in
                            Text(word).font(.dl(.title3, .bold)).foregroundStyle(Color.dlText)
                                .frame(maxWidth: .infinity, minHeight: 56)
                                .background(Color.dlPanel, in: RoundedRectangle.panel(DLRadius.chip))
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("Password: \(password.joined(separator: " "))")
                    .accessibilityIdentifier("picture-password")
                    Text("Send the picture any way you like. Never put the four words in the same message: without them the picture opens nothing, even if Messages or iCloud keeps a copy. Your friend opens it in DLChat under Join, Open a picture invite.")
                        .font(.dl(.footnote)).foregroundStyle(Color.dlSoft)
                    if let file {
                        ShareLink(item: file) { Text("Share the picture") }
                            .buttonStyle(.dlPrimary).accessibilityIdentifier("share-picture")
                    }
                }
                .padding(DLSpace.lg)
            }
        }
        .task {
            let phrase = phrase, name = name, password = password.joined(separator: " ")
            guard let made = try? await Task.detached(operation: { try PictureInvite.render(phrase: phrase, name: name, password: password) }).value
            else { return }
            image = made
            let url = FileManager.default.temporaryDirectory.appending(path: "DLChat invite.png")
            if (try? PictureInvite.pngData(made).write(to: url, options: .completeFileProtection)) != nil { file = url }
        }
        // The file is encrypted, but there is no reason to leave it behind.
        .onDisappear { if let file { try? FileManager.default.removeItem(at: file) } }
        .preferredColorScheme(.dark)
    }
}
