import SwiftUI
import UIKit

// Reusable pieces from DESIGN.md. Screens compose these and add no styling of their own.

/// Every button is felt as well as seen. `DLButtonStyle` taps on its own; other buttons call `tap()` in their action.
/// iOS skips all of these when System Haptics is off in the iPhone's Settings.
enum Haptics {
    /// A light tap for any button press.
    static func tap() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    /// A tick for moving between choices (tabs, Send/Receive, map range).
    static func select() { UISelectionFeedbackGenerator().selectionChanged() }
    /// Something the button asked for did not happen.
    static func warn() { UINotificationFeedbackGenerator().notificationOccurred(.warning) }
}

struct DLButtonStyle: ButtonStyle {
    enum Kind { case primary, secondary, danger }
    var kind: Kind = .primary
    @Environment(\.isEnabled) private var enabled
    @Environment(\.colorSchemeContrast) private var contrast

    func makeBody(configuration: Configuration) -> some View {
        // Primary: the one neon pill. Secondary: a bone outline, so green stays reserved. Danger: red on panel.
        // Disabled: panel with soft ink and an outline, legible but plainly not ready (a faded neon pill read as broken).
        let fill: Color = switch kind { case .primary: enabled ? .dlGo : .dlPanel; case .secondary: .clear; case .danger: .dlPanel }
        let ink: Color = switch kind {
        case _ where !enabled: .dlSoft
        case .primary: .dlNight
        case .secondary: .dlText
        case .danger: .dlWarn
        }
        configuration.label
            .font(.dl(.title3, .bold))
            .foregroundStyle(ink)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, DLSpace.xs)
            .padding(.horizontal, DLSpace.lg)
            .frame(maxWidth: .infinity, minHeight: DLSize.primary)
            .background(fill, in: DLLook.pill)
            .overlay {
                if kind != .primary || !enabled {
                    DLLook.pill.stroke(contrast == .increased ? Color.dlSoft : (enabled ? Color.dlEdge : Color.dlHairline), lineWidth: contrast == .increased ? 2 : 1)
                }
            }
            .dlGlow(kind == .primary && enabled)
            .animation(.snappy(duration: 0.2), value: enabled)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(duration: 0.2), value: configuration.isPressed)
            .sensoryFeedback(.impact(weight: .light), trigger: configuration.isPressed) { _, pressed in pressed }
    }
}

extension ButtonStyle where Self == DLButtonStyle {
    static var dlPrimary: DLButtonStyle { .init(kind: .primary) }
    static var dlSecondary: DLButtonStyle { .init(kind: .secondary) }
    static var dlDanger: DLButtonStyle { .init(kind: .danger) }
}

/// Fields need their own edge: Panel Slate on Night Slate is only about 1.15:1 (the Edge Rule).
struct DLFieldStyle: ViewModifier {
    var focused: Bool
    var minHeight: CGFloat = 0
    /// Focuses the field from anywhere in the box. The text field is smaller than the box (padding, minHeight),
    /// so without this a tap there misses it, or hits a screen's dismiss-keyboard gesture.
    var onTap: (() -> Void)?
    @Environment(\.colorSchemeContrast) private var contrast
    func body(content: Content) -> some View {
        content
            .frame(maxWidth: .infinity, minHeight: minHeight, alignment: .topLeading)
            .font(.dl(.title2))
            .foregroundStyle(Color.dlText)
            .padding(18)
            .background(Color.dlPanel, in: RoundedRectangle.panel())
            .overlay(RoundedRectangle.panel().stroke(focused ? Color.dlGo : Color.dlSoft, lineWidth: focused ? 2 : (contrast == .increased ? 2.5 : 1.5)))
            .dlGlow(focused, radius: 10)
            .contentShape(RoundedRectangle.panel())
            .onTapGesture { onTap?() }
    }
}

/// Every chat's message box (group Chat, Meshtastic chats, Internet Messages) works like Messages:
/// one line when empty, taller with each line of text up to `maxLines`, then the text scrolls inside
/// the box. After Send the box is empty again, so it drops back to one line.
struct ChatBoxStyle: ViewModifier {
    static let maxLines = 5
    func body(content: Content) -> some View {
        content
            .lineLimit(1...Self.maxLines)
            .font(.dl(.body))
            .foregroundStyle(Color.dlText)
            .padding(.vertical, 12)
            .frame(minHeight: DLSize.control)
    }
}

extension View {
    func chatBox() -> some View { modifier(ChatBoxStyle()) }

    func dlField(focused: Bool, minHeight: CGFloat = 0, onTap: (() -> Void)? = nil) -> some View {
        modifier(DLFieldStyle(focused: focused, minHeight: minHeight, onTap: onTap))
    }
}

struct WordChip: View {
    let word: String
    var missing = false
    @Environment(\.colorSchemeContrast) private var contrast
    var body: some View {
        Text(word)
            .font(.dl(.callout, .semibold))
            .foregroundStyle(missing ? Color.dlWarn : Color.dlText)
            .minimumScaleFactor(0.7).lineLimit(1)
            .frame(maxWidth: .infinity, minHeight: DLSize.control)
            .background(Color.dlPanel, in: DLLook.pill)
            .overlay(DLLook.pill.stroke(missing ? Color.dlWarn : (contrast == .increased ? Color.dlSoft : Color.dlHairline), lineWidth: missing || contrast == .increased ? 2 : 1))
            .accessibilityLabel(word == "?" ? "Missing word" : missing ? "\(word), not on the word list" : word)
    }
}

/// Send / Receive: the active mode is Console White, so green stays reserved for the one primary action.
struct ModeSwitch: View {
    @Binding var mode: Int
    let labels: [String]
    @Environment(\.colorSchemeContrast) private var contrast
    var body: some View {
        HStack(spacing: DLSpace.sm) {
            ForEach(labels.indices, id: \.self) { i in
                Button { Haptics.select(); withAnimation(.spring(duration: 0.2)) { mode = i } } label: {
                    Text(labels[i])
                        .font(.dl(.title3, .bold))
                        .foregroundStyle(mode == i ? Color.dlNight : Color.dlSoft)
                        .minimumScaleFactor(0.7).lineLimit(1)
                        .padding(.horizontal, DLSpace.md)
                        .frame(maxWidth: .infinity, minHeight: 64)
                        .background(mode == i ? Color.dlText : Color.dlPanel, in: DLLook.pill)
                        .overlay { if contrast == .increased && mode != i { DLLook.pill.stroke(Color.dlSoft, lineWidth: 2) } }
                }
                .accessibilityAddTraits(mode == i ? .isSelected : [])
            }
        }
    }
}

/// The app's main sections as a slider under the top bar: always on screen, keyboard up or not,
/// so no section can trap you. The highlight slides to the chosen tab.
struct TabSlider: View {
    @Binding var selection: Int
    let labels: [String]
    @Namespace private var highlight
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 0) {
            ForEach(labels.indices, id: \.self) { i in
                // Not withAnimation: that would cross-fade the whole screen below. Only the capsule moves
                // (the .animation below); the content swaps at once, like a system tab bar.
                Button { Haptics.select(); selection = i } label: {
                    Text(labels[i].uppercased())
                        .dlCaps(.footnote)
                        .accessibilityLabel(labels[i])
                        .foregroundStyle(selection == i ? Color.dlNight : Color.dlSoft)
                        .lineLimit(2).multilineTextAlignment(.center)
                        .padding(.horizontal, DLSpace.xs)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background {
                            if selection == i {
                                (DLLook.current == .a ? AnyShape(RoundedRectangle(cornerRadius: 4, style: .continuous)) : AnyShape(DLLook.pill)).fill(Color.dlText).padding(4).matchedGeometryEffect(id: "tab", in: highlight)
                            }
                        }
                        .contentShape(DLLook.pill)
                }
                .accessibilityAddTraits(selection == i ? .isSelected : [])
            }
        }
        // Compact bar: the highlight is inset 4pt, but each tab keeps a full 44pt tap area.
        .animation(reduceMotion ? nil : .spring(duration: 0.25), value: selection)
        .background(Color.dlPanel, in: DLLook.pill)
        .overlay { DLLook.pill.stroke(contrast == .increased ? Color.dlSoft : Color.dlHairline, lineWidth: contrast == .increased ? 2 : 1) }
    }
}

struct GroupPill: View {
    let name: String
    let action: () -> Void
    @Environment(\.colorSchemeContrast) private var contrast
    var body: some View {
        if DLLook.current == .b {
            // Loud and Clear: the group is a caps line, not a container.
            Button(action: { Haptics.tap(); action() }) {
                HStack(spacing: 6) {
                    Text(name.uppercased()).dlCaps(.footnote)
                    Image(systemName: "chevron.down").font(.dl(.caption, .bold))
                }
                .foregroundStyle(Color.dlSoft).frame(minHeight: DLSize.control).contentShape(Rectangle())
            }
            .accessibilityLabel("Group \(name). Open group details")
        } else {
            pill
        }
    }

    private var pill: some View {
        Button(action: { Haptics.tap(); action() }) {
            Label(name, systemImage: "person.3.fill")
                .font(.dl(.headline))
                .foregroundStyle(Color.dlText)
                .padding(.horizontal, DLSpace.md).frame(minHeight: DLSize.control)
                .background(Color.dlPanel, in: DLLook.pill)
                .overlay { DLLook.pill.stroke(contrast == .increased ? Color.dlSoft : Color.dlHairline, lineWidth: contrast == .increased ? 2 : 1) }
        }
        .accessibilityLabel("Group \(name). Open group details")
    }
}

/// Wipe needs a deliberate 3 second hold. VoiceOver gets a custom action, since holding is a gesture.
struct HoldToWipeButton: View {
    var seconds = 3.0
    /// Returns false when the wipe did not finish; the button then says so and can be held again.
    let onWipe: () -> Bool
    @State private var held = false
    @State private var failed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: DLSpace.xs) {
            button
            if failed {
                Text("The wipe did not finish, so some data may remain. Hold again to retry.")
                    .font(.dl(.subheadline, .semibold)).foregroundStyle(Color.dlWarn)
                    .multilineTextAlignment(.center).accessibilityIdentifier("wipe-failed")
            }
        }
    }

    private func wipe() {
        failed = !onWipe()
    }

    private var button: some View {
        Text(held ? "Keep holding…" : "Hold to wipe everything")
            .font(.dl(.title3, .bold))
            .foregroundStyle(Color.dlWarn)
            .frame(maxWidth: .infinity, minHeight: DLSize.primary)
            .background(alignment: .leading) {
                GeometryReader { geo in
                    Rectangle().fill(Color.dlWarn.opacity(0.28))
                        .frame(width: held ? geo.size.width : 0)
                        .animation(held ? .linear(duration: seconds) : .easeOut(duration: reduceMotion ? 0 : 0.2), value: held)
                }
            }
            .background(Color.dlPanel, in: DLLook.pill)
            .clipShape(DLLook.pill)
            .contentShape(DLLook.pill)
            .onLongPressGesture(minimumDuration: seconds, maximumDistance: 40, perform: {
                UINotificationFeedbackGenerator().notificationOccurred(.warning)
                held = false
                wipe()
            }, onPressingChanged: { pressing in if pressing { Haptics.tap() }; held = pressing })
            .accessibilityElement()
            .accessibilityLabel("Wipe everything")
            .accessibilityHint("Press and hold for three seconds. Erases all groups, phrases and messages. This cannot be undone.")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(named: "Wipe everything now", wipe)
    }
}

/// Two buttons side by side, stacked once text is large enough that labels would truncate.
struct ButtonPair<A: View, B: View>: View {
    @ViewBuilder var first: A
    @ViewBuilder var second: B
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: DLSpace.sm) { first; second }
            VStack(spacing: DLSpace.sm) { first; second }
        }
    }
}

/// Picks how long received messages are kept. Choosing a shorter time erases messages at once and
/// cannot be undone, so it asks first.
struct RetentionPicker: View {
    let groups: GroupModel
    var changed: () -> Void = {}
    @State private var pending: Retention?

    private func isShorter(_ new: Retention) -> Bool {
        let old = groups.retention.seconds ?? .infinity
        return (new.seconds ?? .infinity) < old
    }

    var body: some View {
        Picker("Keep messages for", selection: Binding(get: { groups.retention }, set: choose)) {
            ForEach(Retention.allCases) { Text($0.title).tag($0) }
        }
        .pickerStyle(.menu).frame(minHeight: DLSize.control)
        .confirmationDialog("Keep messages for \(pending?.title ?? "")?", isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }), titleVisibility: .visible) {
            Button("Erase older messages", role: .destructive) {
                Haptics.tap()
                if let pending { groups.setRetention(pending); changed() }
                pending = nil
            }
        } message: {
            Text("Messages older than this are erased now. This cannot be undone.")
        }
    }

    private func choose(_ new: Retention) {
        if isShorter(new) { pending = new } else { groups.setRetention(new); changed() }
    }
}

// MARK: Design exploration (`-design A|B|C`)

/// B, Loud and Clear: the sections as plain words; the chosen one is bone, bold and underlined.
struct TextTabs: View {
    @Binding var selection: Int
    let labels: [String]

    var body: some View {
        HStack(spacing: DLSpace.lg) {
            ForEach(labels.indices, id: \.self) { i in
                Button { Haptics.select(); selection = i } label: {
                    Text(labels[i])
                        .font(.dl(.title2, selection == i ? .bold : .medium))
                        .foregroundStyle(selection == i ? Color.dlText : Color.dlSoft)
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .frame(minHeight: DLSize.control)
                        .overlay(alignment: .bottom) { if selection == i { Rectangle().fill(Color.dlText).frame(height: 2) } }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selection == i ? .isSelected : [])
            }
            Spacer(minLength: 0)
        }
    }
}

/// C, Glovebox: the sections as a bottom bar of big keys with icons.
struct BottomTabs: View {
    @Binding var selection: Int
    let labels: [String]
    private let icons = ["arrow.up.circle", "arrow.down.circle", "bubble.left.and.bubble.right", "map"]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(labels.indices, id: \.self) { i in
                Button { Haptics.select(); selection = i } label: {
                    VStack(spacing: 4) {
                        Image(systemName: icons[i]).symbolVariant(selection == i ? .fill : .none)
                            .font(.system(.title2, design: .rounded).weight(.semibold)).frame(height: 28)
                        Text(labels[i].uppercased()).dlCaps(.caption2).accessibilityLabel(labels[i])
                    }
                    .foregroundStyle(selection == i ? Color.dlNight : Color.dlSoft)
                    .frame(maxWidth: .infinity, minHeight: 60)
                    .background { if selection == i { RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.dlText) } }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selection == i ? .isSelected : [])
            }
        }
        .padding(4)
        .background(Color.dlPanel, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}

/// A's squared keys and C's big tiles: an icon over a label. `primary` is the one green action.
struct DLTileStyle: ButtonStyle {
    var primary = false
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        let tile = DLLook.current == .c
        let shape = RoundedRectangle(cornerRadius: tile ? 24 : 8, style: .continuous)
        let on = primary && enabled
        configuration.label
            .font(.dl(tile ? .headline : .footnote, tile ? .bold : .semibold))
            .foregroundStyle(!enabled ? Color.dlSoft : primary ? Color.dlNight : Color.dlText)
            .frame(maxWidth: .infinity, minHeight: tile ? 120 : DLSize.primary, alignment: tile ? .leading : .center)
            .background(on ? Color.dlGo : Color.dlPanel, in: shape)
            .overlay { if !tile && !on { shape.stroke(enabled ? Color.dlEdge : Color.dlHairline, lineWidth: 1) } }
            .dlGlow(on)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(duration: 0.2), value: configuration.isPressed)
            .sensoryFeedback(.impact(weight: .light), trigger: configuration.isPressed) { _, pressed in pressed }
    }
}

/// The label inside a `DLTileStyle` button.
struct TileLabel: View {
    let title: String
    let icon: String
    var body: some View {
        if DLLook.current == .c {
            VStack(alignment: .leading, spacing: DLSpace.xs) {
                Image(systemName: icon).font(.system(.title, design: .rounded).weight(.semibold)).accessibilityHidden(true)
                Spacer(minLength: 0)
                Text(title).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            }
            .padding(DLSpace.md)
        } else {
            VStack(spacing: 6) {
                Image(systemName: icon).font(.dl(.title3, .semibold)).frame(height: 26).accessibilityHidden(true)
                Text(title).lineLimit(2).multilineTextAlignment(.center).minimumScaleFactor(0.8)
            }
            .padding(.horizontal, 4).padding(.vertical, DLSpace.xs)
        }
    }
}

/// B's quiet secondary action: a full-width text row with a chevron and a rule under it.
struct DLRowStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        HStack {
            configuration.label.font(.dl(.title3, .semibold))
            Spacer()
            Image(systemName: "chevron.right").font(.dl(.subheadline, .bold)).foregroundStyle(Color.dlSoft).accessibilityHidden(true)
        }
        .foregroundStyle(enabled ? Color.dlText : Color.dlSoft)
        .frame(minHeight: 52)
        .overlay(alignment: .bottom) { Rectangle().fill(Color.dlHairline).frame(height: 1) }
        .contentShape(Rectangle())
        .opacity(configuration.isPressed ? 0.6 : 1)
        .sensoryFeedback(.impact(weight: .light), trigger: configuration.isPressed) { _, pressed in pressed }
    }
}
