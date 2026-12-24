import AppKit
import SwiftUI

/// A clear window above everything that lets every click through.
final class GhostOverlay {
    let stage = GhostStage()
    private let panel: NSPanel

    init() {
        panel = NSPanel(
            contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = true
        panel.collectionBehavior = [.fullScreenAuxiliary, .ignoresCycle]
        panel.appearance = NSAppearance(named: .aqua)
        panel.contentView = NSHostingView(rootView: GhostView(stage: stage))
    }

    func show(in frame: NSRect) {
        place(in: frame)
        if !panel.isVisible { panel.orderFrontRegardless() }
    }

    func place(in frame: NSRect) {
        if panel.frame != frame { panel.setFrame(frame, display: true) }
    }

    func hide() { panel.orderOut(nil) }

    /// From screen coordinates, which start at the bottom left, to the overlay's own.
    func convert(_ rect: CGRect) -> CGRect {
        CGRect(
            x: rect.minX - panel.frame.minX, y: panel.frame.maxY - rect.maxY, width: rect.width, height: rect.height)
    }

    var contentView: NSView? { panel.contentView }
}
