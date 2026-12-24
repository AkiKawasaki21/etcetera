import AppKit
import EtceteraCore
import PDFKit

/// Connects the desk to its two windows, the ghost overlay and the keyboard.
final class DeskController: NSObject, LedgerGridDelegate {
    private static let gap: CGFloat = 12
    private static let noteHeight: CGFloat = 52
    /// A Tab this soon after an offer appears was meant for the spreadsheet.
    private static let offerGrace: TimeInterval = 0.25

    private(set) var desk: Desk
    private(set) var folder: InvoiceFolder
    let overlay = GhostOverlay()
    private(set) var ledgerWindow: LedgerWindow!
    private(set) var invoicesWindow: InvoicesWindow!

    private var press = TabPress()
    private var offerShownAt: TimeInterval?
    private var rehearsal: Task<Void, Never>?
    private var flightEnd: Task<Void, Never>?
    private var monitor: Any?
    private var isUndoing = false
    private let pages = NSCache<NSString, NSImage>()

    var ledger: Ledger { desk.ledger }
    private var isSample: Bool { folder.url.standardizedFileURL == SampleFolder.url?.standardizedFileURL }
    var canRehearse: Bool { isSample && rehearsal == nil && desk.ledger.filledRowCount == 0 }

    init(folder: InvoiceFolder, screen: NSRect) {
        self.folder = folder
        desk = Desk(documents: folder.documents)
        super.init()
        makeWindows(in: screen)
        start(folder)
    }

    func showWindows() {
        invoicesWindow.orderFront(nil)
        ledgerWindow.makeKeyAndOrderFront(nil)
        watchWindows()
        watchKeyboard()
        refresh()
    }

    // MARK: Actions

    func open(_ folder: InvoiceFolder) {
        self.folder = folder
        startOver()
        invoicesWindow.show(folder)
    }

    func startOver() {
        ledgerWindow.grid.cancelEditing()
        rehearsal?.cancel()
        rehearsal = nil
        overlay.stage.pointer = nil
        desk.stopRun()
        desk = Desk(documents: folder.documents)
        start(folder)
        ledgerWindow.grid.select(CellAddress(row: 0, column: 0))
        ledgerWindow.reveal(row: 0)
        if let first = folder.files.first { invoicesWindow.open(first.source.id) }
        refresh()
    }

    func undo() {
        if ledgerWindow.grid.isEditing { return ledgerWindow.grid.undoTyping() }
        if rehearsal != nil { return startOver() }
        // The offer comes back where it was. It has been explained once already.
        isUndoing = true
        desk.undo()
        isUndoing = false
        press = TabPress()
    }

    private func start(_ folder: InvoiceFolder) {
        press = TabPress()
        offerShownAt = nil
        pages.removeAllObjects()
        previewed = nil
        overlay.stage.isFlying = false
        desk.onChange = { [weak self] in self?.deskChanged() }
    }

    func grid(_ grid: LedgerGridView, didEnter value: String, at address: CellAddress, isPasted: Bool) {
        // What was copied is still selected on the page, unless it came from somewhere else.
        let selection = isPasted ? invoicesWindow.selectedText() : nil
        desk.write(value, at: address, from: selection?.text.collapsingSpaces == value ? selection : nil)
    }

    private func personOpened(_ id: String) {
        // A cell that is still being typed is about the invoice they were just looking at.
        ledgerWindow.grid.commitEditing()
        desk.openDocumentID = id
        invoicesWindow.open(id)
    }

    private func deskChanged() {
        let hadOffer = offerShownAt != nil
        if desk.suggestion != nil, !hadOffer {
            offerShownAt = ProcessInfo.processInfo.systemUptime
            if !isUndoing { fly() }
        } else if desk.suggestion == nil {
            offerShownAt = nil
        }
        if let id = desk.openDocumentID { invoicesWindow.open(id) }
        if let next = desk.suggestion?.rows.first { ledgerWindow.reveal(row: next.row) }
        ledgerWindow.grid.needsDisplay = true
        refresh()
    }

    /// Plays the values flying to their cells, once per offer.
    private func fly() {
        overlay.stage.flight += 1
        overlay.stage.isFlying = true
    }

    // MARK: Keyboard

    private func watchKeyboard() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { [weak self] event in
            guard let self else { return event }
            return self.handle(event) ? nil : event
        }
    }

    private enum KeyCode { static let tab: UInt16 = 48, escape: UInt16 = 53 }

    /// Returns true when the key was for Etcetera rather than the spreadsheet.
    func handle(_ event: NSEvent) -> Bool {
        let isPlain = event.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty
        switch (event.keyCode, event.type) {
        case (KeyCode.tab, .keyUp):
            perform(press.up())
            return false
        case (KeyCode.tab, .keyDown) where press.isDown:
            return true
        case (KeyCode.tab, .keyDown) where isPlain && offerIsOpen:
            guard let shown = offerShownAt, event.timestamp - shown > Self.offerGrace else { return true }
            perform(press.down(at: event.timestamp, isRepeat: event.isARepeat))
            return true
        case (KeyCode.escape, .keyDown) where rehearsal != nil:
            startOver()
            return true
        case (KeyCode.escape, .keyDown) where offerIsOpen:
            desk.dismissSuggestion()
            return true
        default:
            return false
        }
    }

    private var offerIsOpen: Bool {
        desk.suggestion != nil && ledgerWindow.isOpen && !ledgerWindow.grid.isEditing && rehearsal == nil
    }

    private func perform(_ action: TabPress.Action?) {
        switch action {
        case .acceptOne:
            overlay.stage.isFlying = false
            desk.acceptNext()
            waitForHold()
        case .runRest: desk.startRun()
        case .stop: desk.stopRun()
        case nil: break
        }
    }

    private func waitForHold() {
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(TabPress.holdDelay + 0.01))
            guard let self else { return }
            self.perform(self.press.tick(at: ProcessInfo.processInfo.systemUptime))
        }
    }

    // MARK: Rehearsal

    func rehearse() {
        guard canRehearse else { return }
        rehearsal = Task { [weak self] in
            for invoice in Rehearsal.sample { await self?.play(invoice) }
            guard let self, !Task.isCancelled else { return }
            self.overlay.stage.pointer = nil
            self.rehearsal = nil
            self.refresh()
        }
        refresh()
    }

    private func play(_ invoice: Rehearsal.Invoice) async {
        guard !Task.isCancelled, let file = folder.file(invoice.file) else { return }
        invoicesWindow.open(invoice.file)
        desk.openDocumentID = invoice.file
        for step in invoice.steps {
            guard let range = file.source.text.range(of: step.copied) else { continue }
            invoicesWindow.pageView.setCurrentSelection(selection(of: range, in: file), animate: false)
            if let page = invoicesWindow.pageScreenFrame, let source = rect(of: range, in: file, pageFrame: page) {
                overlay.stage.pointer = CGPoint(x: source.maxX, y: source.midY)
            }
            guard await pause() else { return }
            ledgerWindow.grid.select(step.address)
            if let cell = ledgerWindow.screenFrame(of: step.address).map(overlay.convert) {
                overlay.stage.pointer = CGPoint(x: cell.midX, y: cell.midY)
            }
            guard await pause() else { return }
            // Whatever the person clicked meanwhile, this row is about this invoice.
            desk.openDocumentID = invoice.file
            desk.write(step.written, at: step.address)
        }
        invoicesWindow.pageView.clearSelection()
    }

    private func pause() async -> Bool {
        try? await Task.sleep(for: .seconds(RehearsalPace.pause))
        return !Task.isCancelled
    }

    // MARK: Drawing the overlay

    private func watchWindows() {
        let center = NotificationCenter.default
        let changes: [(Notification.Name, Any?)] = [
            (NSWindow.didMoveNotification, nil), (NSWindow.didResizeNotification, nil),
            (NSWindow.didChangeScreenNotification, nil), (NSWindow.didMiniaturizeNotification, nil),
            (NSWindow.didDeminiaturizeNotification, nil), (NSWindow.willCloseNotification, nil),
            (NSWindow.didBecomeKeyNotification, nil), (NSWindow.didResignKeyNotification, nil),
            (NSView.boundsDidChangeNotification, ledgerWindow.scrolledContent),
            (.PDFViewScaleChanged, invoicesWindow.pageView),
        ]
        for (name, object) in changes {
            center.addObserver(self, selector: #selector(windowsChanged), name: name, object: object)
        }
        center.addObserver(
            self, selector: #selector(windowsChanged), name: NSApplication.didBecomeActiveNotification, object: nil)
        center.addObserver(
            self, selector: #selector(appLeft), name: NSApplication.didResignActiveNotification, object: nil)
    }

    @objc private func windowsChanged(_ notification: Notification) {
        guard notification.object as? NSWindow !== overlay.contentView?.window else { return }
        ledgerWindow.grid.needsDisplay = true
        // Closing is announced before it happens.
        if notification.name == NSWindow.willCloseNotification { DispatchQueue.main.async { self.refresh() } }
        refresh()
    }

    /// The key-up goes to another app, so a held Tab has to be let go here.
    @objc private func appLeft() {
        perform(press.up())
        overlay.hide()
    }

    func refresh() {
        // The overlay floats above every app, so it is only there while this one is in front.
        guard NSApp.isActive, let screen = ledgerWindow.screen, ledgerWindow.isVisible, !ledgerWindow.isMiniaturized
        else {
            overlay.hide()
            return
        }
        overlay.show(in: screen.frame)
        let scene = makeScene()
        if scene.note != overlay.stage.scene?.note { announce(scene.note) }
        overlay.stage.scene = scene
    }

    /// The overlay is only pictures to VoiceOver, so its message is read out instead.
    private func announce(_ note: Note) {
        guard !desk.isRunning else { return }
        NSAccessibility.post(
            element: ledgerWindow as Any, notification: .announcementRequested,
            userInfo: [.announcement: note.spoken, .priority: NSAccessibilityPriorityLevel.high.rawValue])
    }

    func makeScene() -> GhostScene {
        let ledgerFrame = overlay.convert(ledgerWindow.frame)
        var scene = GhostScene(
            note: Note.describing(desk, canRehearse: canRehearse),
            noteCenter: CGPoint(x: ledgerFrame.midX, y: ledgerFrame.maxY - Self.noteHeight))
        if rehearsal != nil, desk.suggestion == nil { scene.note.detail = "This part is you. Press esc to do it yourself." }
        guard let suggestion = desk.suggestion, let row = suggestion.rows.first, let file = folder.file(row.documentID)
        else { return scene }
        let page = row.cells.lazy.compactMap { $0.value.source }.first.flatMap(file.location)?.page ?? 0
        let isPageShown = invoicesWindow.isOpen && !invoicesWindow.isMiniaturized
        let pageFrame = isPageShown ? invoicesWindow.pageScreenFrame : nil
        if let pageFrame, let image = pageImage(page, of: file) {
            scene.peek = GhostScene.Peek(title: row.documentID, image: image, frame: overlay.convert(pageFrame))
        }
        scene.cells = row.cells.compactMap { cell in
            guard let frame = ledgerWindow.screenFrame(of: cell.address) else { return nil }
            let source = cell.value.source.flatMap { range in
                pageFrame.flatMap { rect(of: range, in: file, pageFrame: $0, onPage: page) }
            }
            return GhostScene.Cell(
                id: cell.address, frame: overlay.convert(frame), text: cell.value.text,
                isRightAligned: cell.address.column == 3, hasConcern: cell.value.concern != nil, source: source,
                rule: suggestion.rules[cell.address.column])
        }
        return scene
    }

    /// Where some text of a file is in the overlay, if its page were shown in `pageFrame`.
    private func rect(
        of range: Range<String.Index>, in file: InvoiceFolder.File, pageFrame: CGRect, onPage wanted: Int? = nil
    ) -> CGRect? {
        guard let location = file.location(of: range), wanted == nil || wanted == location.page,
            let page = document(for: file)?.page(at: location.page),
            let selection = page.selection(for: location.range)
        else { return nil }
        let bounds = page.bounds(for: .cropBox), text = selection.bounds(for: page)
        guard bounds.width > 0, bounds.height > 0 else { return nil }
        let frame = overlay.convert(pageFrame)
        return CGRect(
            x: frame.minX + (text.minX - bounds.minX) / bounds.width * frame.width,
            y: frame.minY + (bounds.maxY - text.maxY) / bounds.height * frame.height,
            width: text.width / bounds.width * frame.width, height: text.height / bounds.height * frame.height)
    }

    private func selection(of range: Range<String.Index>, in file: InvoiceFolder.File) -> PDFSelection? {
        file.location(of: range).flatMap { location in
            invoicesWindow.pageView.document?.page(at: location.page)?.selection(for: location.range)
        }
    }

    /// The last file read for a preview, so its page and its text rectangles share one document.
    private var previewed: (id: String, document: PDFDocument)?

    private func document(for file: InvoiceFolder.File) -> PDFDocument? {
        if let previewed, previewed.id == file.source.id { return previewed.document }
        guard let document = PDFDocument(url: file.url) else { return nil }
        previewed = (file.source.id, document)
        return document
    }

    private func pageImage(_ number: Int, of file: InvoiceFolder.File) -> NSImage? {
        let key = "\(file.source.id)#\(number)" as NSString
        if let image = pages.object(forKey: key) { return image }
        guard let page = document(for: file)?.page(at: number) else { return nil }
        let size = page.bounds(for: .cropBox).size
        let image = page.thumbnail(of: CGSize(width: size.width * 2.5, height: size.height * 2.5), for: .cropBox)
        pages.setObject(image, forKey: key)
        return image
    }

    // MARK: Windows

    private func makeWindows(in screen: NSRect) {
        let height = min(screen.height - 2 * Self.gap, 800)
        let ledgerWidth = LedgerLayout.windowWidth
        let invoicesWidth = min(660, screen.width - ledgerWidth - 3 * Self.gap)
        let left = screen.midX - (invoicesWidth + Self.gap + ledgerWidth) / 2
        let bottom = screen.midY - height / 2
        invoicesWindow = InvoicesWindow(
            frame: NSRect(x: left, y: bottom, width: invoicesWidth, height: height), folder: folder
        ) { [weak self] id in
            self?.personOpened(id)
        }
        ledgerWindow = LedgerWindow(
            frame: NSRect(x: left + invoicesWidth + Self.gap, y: bottom, width: ledgerWidth, height: height))
        ledgerWindow.grid.delegate = self
    }
}
