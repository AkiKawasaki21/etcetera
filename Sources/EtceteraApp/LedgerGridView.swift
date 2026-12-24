import AppKit
import EtceteraCore

protocol LedgerGridDelegate: AnyObject {
    var ledger: Ledger { get }
    func grid(_ grid: LedgerGridView, didEnter value: String, at address: CellAddress, isPasted: Bool)
}

/// A small spreadsheet: click or use the arrow keys, type or paste, Tab and Return to move on.
final class LedgerGridView: NSView, NSTextFieldDelegate {
    weak var delegate: LedgerGridDelegate?
    private(set) var selection = CellAddress(row: 0, column: 0)
    /// Where Return goes back to after moving along a row with Tab.
    private var rowStart = 0
    private var editor: NSTextField?
    var pasteboard = NSPasteboard.general

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    private var layoutMap: LedgerLayout { LedgerLayout(width: bounds.width) }

    var isEditing: Bool { editor != nil }

    func frame(of address: CellAddress) -> CGRect { layoutMap.frame(of: address) }

    func select(_ address: CellAddress) {
        commitEditing()
        selection = CellAddress(
            row: min(max(address.row, 0), Ledger.rowCount - 1),
            column: min(max(address.column, 0), Ledger.columns.count - 1))
        scrollToVisible(frame(of: selection).insetBy(dx: 0, dy: -LedgerLayout.headerHeight))
        needsDisplay = true
        NSAccessibility.post(element: self, notification: .selectedCellsChanged)
    }

    // MARK: Mouse and keyboard

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        guard let address = layoutMap.address(at: convert(event.locationInWindow, from: nil)) else { return }
        select(address)
        rowStart = address.column
        if event.clickCount == 2 { beginEditing(with: nil) }
    }

    override func keyDown(with event: NSEvent) {
        if event.modifierFlags.intersection([.command, .control]).isEmpty { interpretKeyEvents([event]) }
        else { super.keyDown(with: event) }
    }

    override func insertText(_ insertString: Any) {
        guard let text = insertString as? String else { return }
        beginEditing(with: text)
    }

    override func moveUp(_ sender: Any?) { move(rows: -1) }
    override func moveDown(_ sender: Any?) { move(rows: 1) }
    override func moveLeft(_ sender: Any?) { move(columns: -1) }
    override func moveRight(_ sender: Any?) { move(columns: 1) }
    override func insertTab(_ sender: Any?) { move(columns: 1) }
    override func insertBacktab(_ sender: Any?) { move(columns: -1) }
    override func insertNewline(_ sender: Any?) { select(CellAddress(row: selection.row + 1, column: rowStart)) }
    override func deleteBackward(_ sender: Any?) { enter("", isPasted: false) }
    override func deleteForward(_ sender: Any?) { enter("", isPasted: false) }

    private func move(rows: Int = 0, columns: Int = 0) {
        select(CellAddress(row: selection.row + rows, column: selection.column + columns))
        if rows != 0 { rowStart = selection.column }
    }

    @objc func copy(_ sender: Any?) {
        pasteboard.clearContents()
        pasteboard.setString(delegate?.ledger[selection] ?? "", forType: .string)
    }

    @objc func paste(_ sender: Any?) {
        guard let text = pasteboard.string(forType: .string) else { return NSSound.beep() }
        enter(text, isPasted: true)
    }

    private func enter(_ text: String, isPasted: Bool) {
        let value = text.collapsingSpaces
        delegate?.grid(self, didEnter: value, at: selection, isPasted: isPasted)
        needsDisplay = true
    }

    // MARK: Editing in place

    private func beginEditing(with text: String?) {
        guard editor == nil else { return }
        let field = NSTextField(string: text ?? delegate?.ledger[selection] ?? "")
        field.frame = frame(of: selection).insetBy(dx: 2, dy: 3).offsetBy(dx: 0, dy: 1)
        field.font = Theme.cellFont
        field.textColor = Theme.ink
        field.backgroundColor = Theme.paper
        field.isBordered = false
        field.focusRingType = .none
        field.delegate = self
        field.setAccessibilityLabel("Editing \(Ledger.columns[selection.column]), row \(selection.row + 1)")
        addSubview(field)
        editor = field
        window?.makeFirstResponder(field)
        field.currentEditor()?.selectedRange = NSRange(location: field.stringValue.utf16.count, length: 0)
    }

    func commitEditing() {
        guard let field = editor else { return }
        let value = field.stringValue
        endEditing()
        enter(value, isPasted: false)
    }

    /// Leaves the cell as it was.
    func cancelEditing() { if isEditing { endEditing() } }

    /// Takes back typing in the open cell.
    func undoTyping() { editor?.currentEditor()?.undoManager?.undo() }

    private func endEditing() {
        let field = editor
        editor = nil
        field?.removeFromSuperview()
        window?.makeFirstResponder(self)
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy command: Selector) -> Bool {
        switch command {
        case #selector(insertTab), #selector(insertBacktab), #selector(insertNewline), #selector(moveUp),
            #selector(moveDown):
            commitEditing()
            perform(command, with: nil)
        case #selector(cancelOperation):
            endEditing()
        default:
            return false
        }
        return true
    }

    func controlTextDidEndEditing(_ notification: Notification) { commitEditing() }

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        Theme.paper.setFill()
        dirtyRect.fill()
        Theme.margin.setFill()
        NSRect(x: 0, y: dirtyRect.minY, width: LedgerLayout.gutter, height: dirtyRect.height).fill()
        let first = max(0, Int(dirtyRect.minY / LedgerLayout.rowHeight))
        let last = min(Ledger.rowCount - 1, Int(dirtyRect.maxY / LedgerLayout.rowHeight))
        guard first <= last else { return }
        for row in first...last { drawRow(row) }
        drawColumnRules(in: dirtyRect)
        drawSelection()
    }

    private func drawRow(_ row: Int) {
        let y = CGFloat(row) * LedgerLayout.rowHeight
        let origin = delegate?.ledger.origins[row]
        if origin == .etceteraWithDoubts {
            Theme.amberPaper.setFill()
            NSRect(x: LedgerLayout.gutter, y: y, width: bounds.width, height: LedgerLayout.rowHeight).fill()
        }
        Theme.rule.setFill()
        NSRect(x: 0, y: y + LedgerLayout.rowHeight - 1, width: bounds.width, height: 1).fill()

        let gutter = NSRect(x: 0, y: y, width: LedgerLayout.gutter, height: LedgerLayout.rowHeight)
        let isOurs = origin == .etcetera || origin == .etceteraWithDoubts
        GridText.draw(
            isOurs ? Theme.ditto : "\(row + 1)", in: gutter, alignment: .center, font: isOurs ? Theme.dittoFont : Theme.headerFont,
            color: origin == .etceteraWithDoubts ? Theme.amber : isOurs ? Theme.carbon : Theme.fadedInk)
        for column in Ledger.columns.indices {
            let address = CellAddress(row: row, column: column)
            guard let value = delegate?.ledger[address], !value.isEmpty else { continue }
            GridText.draw(
                value, in: frame(of: address), alignment: LedgerLayout.isNumeric(value) && column == 3 ? .right : .left,
                font: Theme.cellFont, color: Theme.ink)
        }
    }

    private func drawColumnRules(in rect: NSRect) {
        Theme.rule.setFill()
        for column in Ledger.columns.indices {
            NSRect(x: layoutMap.xRange(of: column).lowerBound - 1, y: rect.minY, width: 1, height: rect.height).fill()
        }
    }

    private func drawSelection() {
        guard window?.isKeyWindow == true || isEditing else { return }
        let ring = NSBezierPath(rect: frame(of: selection).offsetBy(dx: -0.5, dy: -0.5))
        ring.lineWidth = 2
        Theme.ink.setStroke()
        ring.stroke()
    }

    // MARK: Accessibility

    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .table }
    override func accessibilityLabel() -> String? { "Ledger" }

    override func accessibilityChildren() -> [Any]? {
        let lastRow = max(delegate?.ledger.values.keys.map(\.row).max() ?? 0, selection.row)
        let addresses = (0...lastRow).flatMap { row in
            Ledger.columns.indices.map { CellAddress(row: row, column: $0) }
        }
        return addresses.map(accessibilityCell)
    }

    override func accessibilitySelectedCells() -> [Any]? { [accessibilityCell(selection)] }

    private func accessibilityCell(_ address: CellAddress) -> NSAccessibilityElement {
        let element = NSAccessibilityElement(), frame = frame(of: address)
        let needsCheck = delegate?.ledger.origins[address.row] == .etceteraWithDoubts
        element.setAccessibilityRole(.cell)
        element.setAccessibilityParent(self)
        element.setAccessibilityLabel(
            "\(Ledger.columns[address.column]), row \(address.row + 1)" + (needsCheck ? ", needs checking" : ""))
        element.setAccessibilityValue(delegate?.ledger[address] ?? "")
        // Accessibility counts from the bottom, even though this view counts from the top.
        element.setAccessibilityFrameInParentSpace(
            CGRect(x: frame.minX, y: bounds.height - frame.maxY, width: frame.width, height: frame.height))
        element.setAccessibilitySelected(address == selection)
        return element
    }
}

extension String {
    /// Line breaks and runs of spaces become single spaces.
    var collapsingSpaces: String { split(whereSeparator: \.isWhitespace).joined(separator: " ") }
}

/// One line of text in a cell, cut off with an ellipsis when it is too long.
enum GridText {
    static func draw(_ text: String, in frame: CGRect, alignment: NSTextAlignment, font: NSFont, color: NSColor) {
        let style = NSMutableParagraphStyle()
        style.alignment = alignment
        style.lineBreakMode = .byTruncatingTail
        let height = ceil(font.ascender - font.descender)
        let line = frame.insetBy(dx: alignment == .center ? 0 : LedgerLayout.padding, dy: (frame.height - height) / 2)
        NSAttributedString(
            string: text, attributes: [.font: font, .foregroundColor: color, .paragraphStyle: style]
        ).draw(with: line, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
    }
}

/// Column names, which stay put while the rows scroll.
final class LedgerHeaderView: NSView {
    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        Theme.margin.setFill()
        bounds.fill()
        let layout = LedgerLayout(width: bounds.width)
        for (column, title) in Ledger.columns.enumerated() {
            let columns = layout.xRange(of: column)
            let frame = CGRect(
                x: columns.lowerBound, y: 0, width: columns.upperBound - columns.lowerBound, height: bounds.height)
            GridText.draw(
                title, in: frame, alignment: title == "Total" ? .right : .left, font: Theme.headerFont,
                color: Theme.fadedInk)
        }
        Theme.fadedInk.withAlphaComponent(0.45).setFill()
        NSRect(x: 0, y: bounds.maxY - 1, width: bounds.width, height: 1).fill()
    }
}
