import SwiftUI

// Design tokens from DESIGN.md. Change a value there and here together.

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
    static let dlNight = Color(hex: 0x11161C)     // screen background
    static let dlPanel = Color(hex: 0x1C242E)     // panels, fields, chips
    static let dlHairline = Color(hex: 0x384554)  // dividers only, never a control edge
    static let dlText = Color(hex: 0xEDF2F7)
    static let dlSoft = Color(hex: 0xA3B3C4)      // secondary text and field edges
    static let dlGo = Color(hex: 0x40D685)        // the one primary action, verified
    static let dlWarn = Color(hex: 0xFF7366)      // missing word, destructive
}

enum DLRadius {
    static let chip: CGFloat = 14
    static let panel: CGFloat = 22
}

enum DLSpace {
    static let xs: CGFloat = 8
    static let sm: CGFloat = 12
    static let md: CGFloat = 16
    static let lg: CGFloat = 20
}

enum DLSize {
    static let control: CGFloat = 48   // smallest tappable thing
    static let primary: CGFloat = 72   // primary and secondary buttons
}

extension Font {
    static func dl(_ style: Font.TextStyle, _ weight: Font.Weight = .regular) -> Font {
        .system(style, design: .rounded, weight: weight)
    }
}

extension RoundedRectangle {
    static func panel(_ r: CGFloat = DLRadius.panel) -> RoundedRectangle { RoundedRectangle(cornerRadius: r, style: .continuous) }
}
