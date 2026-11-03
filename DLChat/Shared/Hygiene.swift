import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Device hygiene: what the app does so plaintext and secrets leave as little trace as possible.
enum Hygiene {
    /// Decrypted text stays on this phone (no Universal Clipboard) and expires.
    static let pasteboardLifetime: TimeInterval = 60

    static func copyPlaintext(_ text: String, to pasteboard: UIPasteboard = .general, now: Date = Date()) {
        pasteboard.setItems(
            [[UTType.utf8PlainText.identifier: text]],
            options: [.localOnly: true, .expirationDate: now.addingTimeInterval(pasteboardLifetime)])
    }

    /// Extension points the app refuses. Custom keyboards would see every letter typed.
    static func allowsExtensionPoint(_ identifier: UIApplication.ExtensionPointIdentifier) -> Bool {
        identifier != .keyboard
    }
}

final class HygieneAppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, shouldAllowExtensionPointIdentifier extensionPointIdentifier: UIApplication.ExtensionPointIdentifier) -> Bool {
        Hygiene.allowsExtensionPoint(extensionPointIdentifier)
    }
}

/// Puts `PrivacyCover` in its own window above everything, sheets and full-screen covers included.
@MainActor enum PrivacyCoverWindow {
    private static var window: UIWindow?

    static func set(visible: Bool) {
        if !visible { window?.isHidden = true; window = nil; return }
        guard window == nil,
              let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
        let cover = UIWindow(windowScene: scene)
        cover.windowLevel = .alert + 1
        cover.rootViewController = UIHostingController(rootView: PrivacyCover())
        cover.isHidden = false
        window = cover
    }
}

/// Opaque screen shown whenever the app is not active, so the app switcher snapshot is blank.
struct PrivacyCover: View {
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            Image(systemName: "lock.fill").font(.system(size: 48)).foregroundStyle(.white.opacity(0.6))
        }
        .accessibilityHidden(true)
        .accessibilityIdentifier("privacy-cover")
    }
}
