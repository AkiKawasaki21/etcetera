import AppKit
import EtceteraCore

/// Everything the overlay draws, in its own top-left coordinates.
///
/// It only needs frames on the screen, so it doesn't care whose windows are underneath.
struct GhostScene: Equatable {
    struct Cell: Equatable, Identifiable {
        let id: CellAddress
        let frame: CGRect
        /// Nil when the value could not be found.
        let text: String?
        let isRightAligned: Bool
        let hasConcern: Bool
        /// Where the value is on the previewed page.
        let source: CGRect?
        let rule: String?
    }

    struct Peek: Equatable {
        let title: String
        let image: NSImage
        let frame: CGRect
    }

    var cells: [Cell] = []
    var peek: Peek?
    var note: Note
    var noteCenter: CGPoint
}

@Observable
final class GhostStage {
    var scene: GhostScene?
    /// Changes when the values should fly from the page to their cells again.
    var flight = 0
    var isFlying = false
    /// The stand-in for the person's pointer while Etcetera does the first two rows.
    var pointer: CGPoint?
}
