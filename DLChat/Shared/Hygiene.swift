import CryptoKit
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Device hygiene: what the app does so plaintext and secrets leave as little trace as possible.
enum Hygiene {
    /// Decrypted text stays on this phone (no Universal Clipboard) and expires.
    static let pasteboardLifetime: TimeInterval = 60

    /// Digest of the last text this app copied, so a wipe can tell whether the pasteboard still holds it.
    @MainActor private static var lastCopied: Data?

    private static func digest(_ text: String) -> Data { Data(SHA256.hash(data: Data(text.utf8))) }

    @MainActor static func copyPlaintext(_ text: String, to pasteboard: UIPasteboard = .general, now: Date = Date()) {
        lastCopied = digest(text)
        pasteboard.setItems(
            [[UTType.utf8PlainText.identifier: text]],
            options: [.localOnly: true, .expirationDate: now.addingTimeInterval(pasteboardLifetime)])
    }

    /// Wipe: removes the text this app copied, if it is still on the pasteboard, and forgets the radio-rules notice.
    @MainActor static func clearAfterWipe(pasteboard: UIPasteboard = .general, defaults: UserDefaults = .standard) {
        if let copied = lastCopied, let text = pasteboard.string, digest(text) == copied { pasteboard.items = [] }
        lastCopied = nil
        RadioNotice.reset(defaults)
    }

    /// True while the screen is being recorded, mirrored or shared (AirPlay, QuickTime, screen recording).
    /// iOS cannot block screenshots, but the app can hide while a recording runs.
    @MainActor static var screenIsCaptured: Bool {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .contains { $0.traitCollection.sceneCaptureState == .active }
    }

    /// Extension points the app refuses. Custom keyboards would see every letter typed.
    static func allowsExtensionPoint(_ identifier: UIApplication.ExtensionPointIdentifier) -> Bool {
        identifier != .keyboard
    }
}

final class HygieneAppDelegate: NSObject, UIApplicationDelegate {
    /// Set by OnlineModel: fetches the iCloud mailboxes and says whether anything new arrived.
    @MainActor static var onPush: (() async -> Bool)?

    /// iCloud push (a CloudKit subscription fired): fetch the mailboxes before answering, so iOS does
    /// not suspend the app mid-fetch. The notification itself carries no text, so userInfo is not read.
    func application(_ application: UIApplication, didReceiveRemoteNotification userInfo: [AnyHashable: Any],
                     fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void) {
        Task { @MainActor in completionHandler(await Self.handlePush() ? .newData : .noData) }
    }

    @MainActor private static func handlePush() async -> Bool { await onPush?() ?? false }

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

/// Puts `LockView` in its own window above every sheet and full-screen cover (but below the privacy cover),
/// so nothing presented over the main window can stay reachable while the app is locked.
@MainActor enum LockWindow {
    private static var window: UIWindow?
    private static weak var previous: UIWindow?

    static func set(visible: Bool, lock: AppLock, wipe: @escaping () -> Bool) {
        if !visible {
            window?.isHidden = true
            window = nil
            previous?.makeKey()
            previous = nil
            return
        }
        guard window == nil,
              let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
        previous = scene.windows.first { $0.isKeyWindow }
        let cover = UIWindow(windowScene: scene)
        cover.windowLevel = .alert
        let host = UIHostingController(rootView: LockView(lock: lock, wipe: wipe).preferredColorScheme(.dark).tint(Color.dlGo))
        host.view.backgroundColor = UIColor(Color.dlNight)
        host.view.accessibilityViewIsModal = true
        cover.rootViewController = host
        cover.makeKeyAndVisible()
        window = cover
    }
}

/// Opaque screen shown whenever the app is not active, so the app switcher snapshot is blank, and while
/// the screen is recorded or mirrored.
struct PrivacyCover: View {
    let captured = Hygiene.screenIsCaptured
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 16) {
                Image(systemName: "lock.fill").font(.system(size: 48)).foregroundStyle(.white.opacity(0.6))
                if captured {
                    Text("Hidden while the screen is recorded or shared").font(.headline)
                        .foregroundStyle(.white.opacity(0.8)).multilineTextAlignment(.center).padding(.horizontal, 32)
                }
            }
        }
        .accessibilityHidden(true)
        .accessibilityIdentifier("privacy-cover")
    }
}
