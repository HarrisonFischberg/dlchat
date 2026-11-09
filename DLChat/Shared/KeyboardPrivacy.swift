import SwiftUI

/// Autocorrect for fields that hold ordinary writing (messages, group names, search, the debug-log note).
///
/// Off unless the person turns it on in Settings, because with autocorrect on the iOS keyboard
/// remembers typed words (its learned dictionary and QuickType suggestions). That memory lives
/// outside DLChat's sealed store, a wipe cannot reach it, and only Settings > General > Transfer or
/// Reset iPhone > Reset > Reset Keyboard Dictionary clears it.
///
/// Fields that hold exact strings (the phrase, PINs, pasted encrypted words, received words, room
/// words, relay addresses, picture-invite passwords) never use this: they keep
/// `autocorrectionDisabled()` always, since a "correction" would corrupt them and the keyboard
/// would learn secrets. PINs are `SecureField`s, which iOS also keeps out of keyboard learning.
enum KeyboardPrivacy {
    static let autocorrectKey = "keyboard.autocorrect"
    static let autocorrectDefault = false

    static func autocorrectOn(_ defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: autocorrectKey) as? Bool ?? autocorrectDefault
    }

    /// Wipe: back to the default, so the phone looks freshly set up.
    static func reset(_ defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: autocorrectKey)
    }
}

private struct ProseKeyboard: ViewModifier {
    @AppStorage(KeyboardPrivacy.autocorrectKey) private var autocorrect = KeyboardPrivacy.autocorrectDefault
    let capitalization: TextInputAutocapitalization

    func body(content: Content) -> some View {
        content
            .textInputAutocapitalization(capitalization)
            .autocorrectionDisabled(!autocorrect)
    }
}

extension View {
    /// A natural-language field: autocorrect follows the Settings switch (see `KeyboardPrivacy`).
    func proseKeyboard(_ capitalization: TextInputAutocapitalization = .sentences) -> some View {
        modifier(ProseKeyboard(capitalization: capitalization))
    }
}
