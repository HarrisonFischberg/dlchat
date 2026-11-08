import SwiftUI

// Design tokens from DESIGN.md. Change a value there and here together.

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
    // "Blackout Signal" (owner pick 2026-11-07): obsidian and bone soft, neon green the one loud colour.
    static let dlNight = Color(hex: 0x0B0D0C)     // obsidian: screen background
    static let dlPanel = Color(hex: 0x161917)     // panels, fields, chips
    static let dlHairline = Color(hex: 0x2A2E2B)  // panel edges and dividers
    static let dlEdge = Color(hex: 0x3A3F3B)      // outline of secondary buttons
    static let dlText = Color(hex: 0xE8E6DF)      // bone
    static let dlSoft = Color(hex: 0x9C9A93)      // secondary text and field edges (6.4:1 on panel)
    static let dlGo = Color(hex: 0x39FF14)        // neon green: the one primary action and live state
    static let dlWarn = Color(hex: 0xFF7366)      // missing word, destructive
    static let dlWarnOnBone = Color(hex: 0xB3261E) // warnings inside bone bubbles (5.6:1)
    static let dlInkSoft = Color(hex: 0x4A4943)   // secondary text on bone (7.2:1)
}

enum DLRadius {
    static let chip: CGFloat = 14
    static let panel: CGFloat = 28
    static let bubble: CGFloat = 22
}

enum DLSpace {
    static let xs: CGFloat = 8
    static let sm: CGFloat = 12
    static let md: CGFloat = 16
    static let lg: CGFloat = 20
}

enum DLSize {
    static let control: CGFloat = 48   // smallest tappable thing
    static let primary: CGFloat = 64   // primary and secondary buttons (pills)
}

extension Font {
    /// Manrope (bundled, SIL OFL), scaled with Dynamic Type from each style's default size.
    static func dl(_ style: Font.TextStyle, _ weight: Font.Weight = .regular) -> Font {
        let w: Font.Weight = (style == .headline && weight == .regular) ? .semibold : weight
        return .custom("Manrope", size: baseSize(style), relativeTo: style).weight(w)
    }

    private static func baseSize(_ style: Font.TextStyle) -> CGFloat {
        switch style {
        case .largeTitle: 34
        case .title: 28
        case .title2: 22
        case .title3: 20
        case .headline, .body: 17
        case .callout: 16
        case .subheadline: 15
        case .footnote: 13
        case .caption: 12
        case .caption2: 11
        default: 17
        }
    }
}

extension RoundedRectangle {
    static func panel(_ r: CGFloat = DLRadius.panel) -> RoundedRectangle { RoundedRectangle(cornerRadius: r, style: .continuous) }
}

extension View {
    /// Small caps label (tabs, status): semibold and tracked out. Callers pass the text already uppercased
    /// and keep the accessibility label in normal case: .textCase would also uppercase what VoiceOver reads.
    func dlCaps(_ style: Font.TextStyle = .footnote) -> some View {
        font(.dl(style, .semibold)).tracking(1.2)
    }

    /// The neon glow, only on the primary action and live state.
    func dlGlow(_ on: Bool = true, radius: CGFloat = 14) -> some View {
        shadow(color: on ? Color.dlGo.opacity(0.35) : .clear, radius: radius)
    }
}
