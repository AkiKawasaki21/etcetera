import AppKit
import EtceteraCore

/// Only ever scrolls up and down.
private final class VerticalClipView: NSClipView {
    override func constrainBoundsRect(_ proposedBounds: NSRect) -> NSRect {
        var bounds = super.constrainBoundsRect(proposedBounds)
        bounds.origin.x = 0
        return bounds
    }
}

final class LedgerWindow: NSWindow {
    let grid = LedgerGridView()
    private let header = LedgerHeaderView()
    private let scroll = NSScrollView()
    /// False once the person has closed the window.
    private(set) var isOpen = true

    init(frame: NSRect) {
        super.init(
            contentRect: frame, styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered,
            defer: false)
        title = "Ledger"
        subtitle = "2026 invoices"
        isReleasedWhenClosed = false
        appearance = NSAppearance(named: .aqua)
        backgroundColor = Theme.paper
        minSize = NSSize(width: LedgerLayout.windowWidth, height: 320)
        contentView = makeContent()
        setFrame(frame, display: false)
        makeFirstResponder(grid)
    }

    override func close() {
        isOpen = false
        super.close()
    }

    func reopen() {
        isOpen = true
        makeKeyAndOrderFront(nil)
    }

    private func makeContent() -> NSView {
        let content = NSView()
        grid.translatesAutoresizingMaskIntoConstraints = false
        scroll.contentView = VerticalClipView()
        scroll.documentView = grid
        scroll.hasVerticalScroller = true
        // The sheet is always taller than the window. A bar that came and went would change its width.
        scroll.autohidesScrollers = false
        scroll.backgroundColor = Theme.paper
        scroll.contentView.postsBoundsChangedNotifications = true
        for view in [header, scroll] {
            view.translatesAutoresizingMaskIntoConstraints = false
            content.addSubview(view)
            NSLayoutConstraint.activate([
                view.leadingAnchor.constraint(equalTo: content.leadingAnchor),
                view.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            ])
        }
        NSLayoutConstraint.activate([
            // Exactly as wide as the window, so the sheet only ever scrolls up and down.
            grid.topAnchor.constraint(equalTo: scroll.contentView.topAnchor),
            grid.leadingAnchor.constraint(equalTo: scroll.contentView.leadingAnchor),
            grid.widthAnchor.constraint(equalTo: scroll.contentView.widthAnchor),
            grid.heightAnchor.constraint(equalToConstant: CGFloat(Ledger.rowCount) * LedgerLayout.rowHeight),
            header.topAnchor.constraint(equalTo: content.topAnchor),
            header.heightAnchor.constraint(equalToConstant: LedgerLayout.headerHeight),
            scroll.topAnchor.constraint(equalTo: header.bottomAnchor),
            scroll.bottomAnchor.constraint(equalTo: content.bottomAnchor),
        ])
        return content
    }

    var scrolledContent: NSClipView { scroll.contentView }

    /// Where a cell is on the screen, or nil when it is scrolled out of view.
    func screenFrame(of address: CellAddress) -> CGRect? {
        let frame = grid.frame(of: address)
        guard grid.visibleRect.insetBy(dx: 0, dy: -1).contains(frame) else { return nil }
        return convertToScreen(grid.convert(frame, to: nil))
    }

    /// Keeps a row in view with some room below it for what comes next.
    func reveal(row: Int) {
        let frame = grid.frame(of: CellAddress(row: row, column: 0))
        let room = LedgerLayout.rowHeight * 5
        let visible = grid.visibleRect
        guard frame.minY < visible.minY || frame.maxY + room > visible.maxY else { return }
        let top = min(max(0, frame.maxY + room - visible.height), grid.bounds.height - visible.height)
        scroll.contentView.scroll(to: NSPoint(x: 0, y: frame.minY < visible.minY ? frame.minY : top))
        scroll.reflectScrolledClipView(scroll.contentView)
    }
}
