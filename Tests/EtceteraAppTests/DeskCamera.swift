import AppKit
import EtceteraCore
import PDFKit
import Testing
@testable import EtceteraApp

/// Takes pictures of the desk and the overlay without showing any windows.
struct DeskCamera {
    static let screen = NSRect(x: 0, y: 0, width: 1470, height: 890)
    static let samples = URL(filePath: #filePath).deletingLastPathComponent()
        .appending(path: "../../Samples/Invoices").standardizedFileURL

    let controller: DeskController
    let folder: URL
    /// Pixels per point.
    let scale: CGFloat

    init(savingTo folder: URL, scale: CGFloat = 2) async throws {
        _ = NSApplication.shared
        self.folder = folder
        self.scale = scale
        controller = DeskController(folder: try await InvoiceFolder.load(Self.samples), screen: Self.screen)
        controller.overlay.place(in: Self.screen)
    }

    /// Brings the overlay up to date with the desk.
    func prepare(isFlying: Bool = false) {
        for window in [controller.invoicesWindow, controller.ledgerWindow] as [NSWindow] { window.layoutIfNeeded() }
        controller.overlay.stage.isFlying = isFlying
        controller.overlay.stage.scene = controller.makeScene()
    }

    /// Everything under the overlay. `marking` is some text on the open page to show as selected.
    func windows(marking text: String? = nil) throws -> NSBitmapImageRep {
        let windows: [NSWindow] = [controller.invoicesWindow, controller.ledgerWindow]
        let pictures = try windows.map { (try picture(of: $0.contentView?.superview), $0.frame) }
        return try draw(size: Self.screen.size) {
            NSColor(hex: 0x8C98A4).setFill()
            Self.screen.fill()
            for (picture, frame) in pictures { picture.draw(in: frame) }
            drawPage(marking: text)
        }
    }

    /// The finished picture: the overlay as it is now, over `windows`.
    func picture(over windows: NSBitmapImageRep) throws -> NSBitmapImageRep {
        let overlay = NSImage(size: Self.screen.size)
        overlay.addRepresentation(try picture(of: controller.overlay.contentView))
        return try draw(size: Self.screen.size) {
            windows.draw(in: Self.screen)
            overlay.draw(in: Self.screen)
        }
    }

    func save(_ picture: NSBitmapImageRep, as name: String) throws {
        let data = try #require(picture.representation(using: .png, properties: [:]))
        try data.write(to: folder.appending(path: "\(name).png"))
    }

    /// PDF views only draw on a real screen, so the open page is drawn here.
    private func drawPage(marking text: String?) {
        guard let page = controller.invoicesWindow.pageView.currentPage,
            let frame = controller.invoicesWindow.pageScreenFrame, let context = NSGraphicsContext.current?.cgContext
        else { return }
        let bounds = page.bounds(for: .cropBox)
        context.saveGState()
        context.translateBy(x: frame.minX, y: frame.minY)
        context.scaleBy(x: frame.width / bounds.width, y: frame.height / bounds.height)
        NSColor.white.setFill()
        bounds.fill()
        if let text, let found = page.document?.findString(text, withOptions: []).first {
            NSColor.selectedTextBackgroundColor.setFill()
            found.bounds(for: page).insetBy(dx: -1, dy: -1).fill()
        }
        page.draw(with: .cropBox, to: context)
        context.restoreGState()
    }

    private func picture(of view: NSView?) throws -> NSBitmapImageRep {
        let view = try #require(view)
        view.layoutSubtreeIfNeeded()
        let bitmap = try bitmap(size: view.bounds.size)
        view.cacheDisplay(in: view.bounds, to: bitmap)
        return bitmap
    }

    private func draw(size: NSSize, _ drawing: () -> Void) throws -> NSBitmapImageRep {
        let bitmap = try bitmap(size: size)
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        NSGraphicsContext.current?.imageInterpolation = .high
        drawing()
        return bitmap
    }

    private func bitmap(size: NSSize) throws -> NSBitmapImageRep {
        let bitmap = try #require(
            NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale),
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                bytesPerRow: 0, bitsPerPixel: 0))
        bitmap.size = size
        return bitmap
    }
}
