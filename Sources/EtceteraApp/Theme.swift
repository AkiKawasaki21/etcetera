import AppKit
import SwiftUI

/// Bookkeeping stationery: ink on paper, and carbon-copy blue for anything not written yet.
enum Theme {
    static let ink = NSColor(hex: 0x1B1D22)
    static let fadedInk = NSColor(hex: 0x6F6C63)
    static let paper = NSColor(hex: 0xFCFBF7)
    static let margin = NSColor(hex: 0xF4F2EB)
    static let rule = NSColor(hex: 0xE3E0D6)
    static let desk = NSColor(hex: 0xE4E1D8)
    /// Ghost values and everything else Etcetera proposes.
    static let carbon = NSColor(hex: 0x2B3FD6)
    /// Values that need a look.
    static let amber = NSColor(hex: 0x9A4B00)
    static let amberPaper = NSColor(hex: 0xFFEFD0)

    /// Etcetera's mark is the ditto sign: the same again.
    static let ditto = "〃"

    static let cellFont = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .regular)
    static let dittoFont = NSFont.systemFont(ofSize: 17, weight: .bold)
    static let headerFont = NSFont.systemFont(ofSize: 11, weight: .semibold)

    /// Moves across the screen: slow to leave, slow to land.
    static func travel(_ duration: Double) -> Animation { .timingCurve(0.77, 0, 0.175, 1, duration: duration) }
    /// Appears: fast at first.
    static func enter(_ duration: Double) -> Animation { .timingCurve(0.23, 1, 0.32, 1, duration: duration) }
}

extension NSColor {
    convenience init(hex: UInt32) {
        self.init(
            srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

extension Color {
    static let ink = Color(nsColor: Theme.ink)
    static let paper = Color(nsColor: Theme.paper)
    static let carbon = Color(nsColor: Theme.carbon)
    static let amber = Color(nsColor: Theme.amber)
    static let amberPaper = Color(nsColor: Theme.amberPaper)
}
