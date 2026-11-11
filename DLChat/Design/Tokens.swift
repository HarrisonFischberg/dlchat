import SwiftUI

// Design tokens from DESIGN.md. Change a value there and here together.

/// Design exploration (branch design/explore): `-design A|B|C` restyles Send and Chat three ways.
/// DEBUG only; a Release build is always `.base`, the shipped look.
enum DLLook: String {
    case base, a = "A", b = "B", c = "C"
    #if DEBUG
    static let current = DLLook(rawValue: UserDefaults.standard.string(forKey: "design") ?? "") ?? .base
    #else
    static let current = DLLook.base
    #endif

    /// A: squared keys. Everything else: pills.
    static var pill: AnyShape { current == .a ? AnyShape(RoundedRectangle(cornerRadius: 8, style: .continuous)) : AnyShape(Capsule()) }
    static var disc: AnyShape { current == .a ? AnyShape(RoundedRectangle(cornerRadius: 8, style: .continuous)) : AnyShape(Circle()) }
    static func hex(_ base: UInt32, a: UInt32? = nil, c: UInt32? = nil) -> Color {
        Color(hex: current == .a ? a ?? base : current == .c ? c ?? base : base)
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
    // "Blackout Signal" (owner pick 2026-11-07): obsidian and bone soft, neon green the one loud colour.
    static let dlNight = DLLook.hex(0x0B0D0C, a: 0x0A0C0E, c: 0x0E100F)     // obsidian: screen background
    static let dlPanel = DLLook.hex(0x161917, a: 0x14181B, c: 0x1E2320)     // panels, fields, chips
    static let dlHairline = DLLook.hex(0x2A2E2B, a: 0x2A3035, c: 0x2F3531)  // panel edges and dividers
    static let dlEdge = DLLook.hex(0x3A3F3B, a: 0x3B4248, c: 0x424944)      // outline of secondary buttons
    static let dlText = DLLook.hex(0xE8E6DF, a: 0xE1E6E4)      // bone
    static let dlSoft = DLLook.hex(0x9C9A93, a: 0x97A19F, c: 0xA3A199)      // secondary text and field edges (6.4:1 on panel)
    static let dlGo = Color(hex: 0x39FF14)        // neon green: the one primary action and live state
    static let dlWarn = Color(hex: 0xFF7366)      // missing word, destructive
    static let dlWarnOnBone = Color(hex: 0xB3261E) // warnings inside bone bubbles (5.6:1)
    static let dlInkSoft = Color(hex: 0x4A4943)   // secondary text on bone (7.2:1)
}

enum DLRadius {
    static let chip: CGFloat = DLLook.current == .a ? 4 : 14
    static let panel: CGFloat = DLLook.current == .a ? 8 : 28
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
        if DLLook.current == .c { return .system(style, design: .rounded).weight(w) }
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
        font(DLLook.current == .a ? .system(style, design: .monospaced).weight(.semibold) : .dl(style, .semibold))
            .tracking(DLLook.current == .a ? 0.4 : 1.2)
    }

    /// The neon glow, only on the primary action and live state.
    func dlGlow(_ on: Bool = true, radius: CGFloat = 14) -> some View {
        shadow(color: on && DLLook.current != .a && DLLook.current != .b ? Color.dlGo.opacity(0.35) : .clear, radius: radius)
    }
}
