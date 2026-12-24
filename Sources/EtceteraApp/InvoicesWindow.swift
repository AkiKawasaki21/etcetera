import AppKit
import EtceteraCore
import PDFKit

/// A list of files and the open one, like any PDF viewer.
final class InvoicesWindow: NSWindow, NSTableViewDataSource, NSTableViewDelegate {
    private static let listWidth: CGFloat = 148

    let pageView = PDFView()
    private let list = NSTableView()
    private var folder: InvoiceFolder
    private let onOpen: (String) -> Void
    private(set) var openFile: InvoiceFolder.File?
    /// False once the person has closed the window.
    private(set) var isOpen = true

    init(frame: NSRect, folder: InvoiceFolder, onOpen: @escaping (String) -> Void) {
        self.folder = folder
        self.onOpen = onOpen
        super.init(
            contentRect: frame, styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered,
            defer: false)
        title = "Invoices"
        isReleasedWhenClosed = false
        appearance = NSAppearance(named: .aqua)
        minSize = NSSize(width: 460, height: 420)
        contentView = makeContent()
        setFrame(frame, display: false)
        show(folder)
    }

    override func close() {
        isOpen = false
        super.close()
    }

    func reopen() {
        isOpen = true
        makeKeyAndOrderFront(nil)
    }

    func show(_ folder: InvoiceFolder) {
        self.folder = folder
        title = folder.url.lastPathComponent
        subtitle = "\(folder.files.count) files"
            + (folder.skippedCount > 0 ? ", \(folder.skippedCount) without readable text left out" : "")
        list.reloadData()
        openFile = nil
        if let first = folder.files.first { open(first.source.id) }
    }

    /// Shows a file without reporting it back as something the person did.
    func open(_ id: String) {
        guard openFile?.source.id != id, let index = folder.files.firstIndex(where: { $0.source.id == id }) else { return }
        openFile = folder.files[index]
        pageView.document = PDFDocument(url: folder.files[index].url)
        pageView.autoScales = true
        if list.selectedRow != index { list.selectRowIndexes([index], byExtendingSelection: false) }
        list.scrollRowToVisible(index)
    }

    /// What clicking a file in the list does.
    func pick(_ id: String) {
        guard let index = folder.files.firstIndex(where: { $0.source.id == id }) else { return }
        list.selectRowIndexes([index], byExtendingSelection: false)
    }

    /// What is selected on the page, as a place in the file's text.
    func selectedText() -> SelectedText? {
        guard let file = openFile, let selection = pageView.currentSelection, let text = selection.string,
            let page = selection.pages.first, let number = pageView.document?.index(for: page),
            selection.numberOfTextRanges(on: page) > 0,
            let range = file.range(of: selection.range(at: 0, on: page), onPage: number)
        else { return nil }
        // PDFKit counts the line break after the last word as selected.
        let words = file.source.text[range].split(whereSeparator: \.isWhitespace)
        guard let first = words.first, let last = words.last else { return nil }
        return SelectedText(text: text, documentID: file.source.id, range: first.startIndex..<last.endIndex)
    }

    /// Where the open page is on the screen, inside the part of the window that shows it.
    var pageScreenFrame: CGRect? {
        guard let page = pageView.currentPage else { return nil }
        let frame = pageView.convert(page.bounds(for: pageView.displayBox), from: page)
        return convertToScreen(pageView.convert(frame, to: nil))
    }

    private func makeContent() -> NSView {
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("file"))
        column.resizingMask = .autoresizingMask
        list.addTableColumn(column)
        list.headerView = nil
        list.rowHeight = 24
        list.style = .inset
        list.backgroundColor = Theme.margin
        list.dataSource = self
        list.delegate = self
        list.setAccessibilityLabel("Files")
        let scroll = NSScrollView()
        scroll.documentView = list
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true

        pageView.displayMode = .singlePage
        pageView.displaysPageBreaks = true
        pageView.backgroundColor = Theme.desk
        pageView.pageShadowsEnabled = true
        return sideBySide(scroll, pageView)
    }

    private func sideBySide(_ list: NSView, _ page: NSView) -> NSView {
        let content = NSView()
        for view in [list, page] {
            view.translatesAutoresizingMaskIntoConstraints = false
            content.addSubview(view)
            NSLayoutConstraint.activate([
                view.topAnchor.constraint(equalTo: content.topAnchor),
                view.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            ])
        }
        NSLayoutConstraint.activate([
            list.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            list.widthAnchor.constraint(equalToConstant: Self.listWidth),
            page.leadingAnchor.constraint(equalTo: list.trailingAnchor),
            page.trailingAnchor.constraint(equalTo: content.trailingAnchor),
        ])
        return content
    }

    // MARK: File list

    func numberOfRows(in tableView: NSTableView) -> Int { folder.files.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let identifier = NSUserInterfaceItemIdentifier("name")
        let cell = tableView.makeView(withIdentifier: identifier, owner: nil) as? NSTableCellView ?? makeCell(identifier)
        cell.textField?.stringValue = folder.files[row].source.name
        return cell
    }

    private func makeCell(_ identifier: NSUserInterfaceItemIdentifier) -> NSTableCellView {
        let cell = NSTableCellView(), label = NSTextField(labelWithString: "")
        label.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        label.lineBreakMode = .byTruncatingMiddle
        label.translatesAutoresizingMaskIntoConstraints = false
        cell.identifier = identifier
        cell.textField = label
        cell.addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: cell.leadingAnchor),
            label.trailingAnchor.constraint(equalTo: cell.trailingAnchor),
            label.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
        ])
        return cell
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        guard folder.files.indices.contains(list.selectedRow) else { return }
        let id = folder.files[list.selectedRow].source.id
        guard id != openFile?.source.id else { return }
        open(id)
        onOpen(id)
    }
}
