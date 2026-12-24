import AppKit
import UniformTypeIdentifiers

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuItemValidation {
    private var controller: DeskController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = MainMenu.make(target: self)
        guard let sample = SampleFolder.url else {
            present(CocoaError(.fileNoSuchFile), title: "The sample invoices are missing.")
            return
        }
        load(sample)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    private func load(_ url: URL) {
        Task {
            do {
                show(try await InvoiceFolder.load(url))
            } catch {
                present(error, title: error.localizedDescription)
            }
        }
    }

    private func show(_ folder: InvoiceFolder) {
        if let controller {
            controller.open(folder)
        } else {
            let controller = DeskController(folder: folder, screen: NSScreen.main?.visibleFrame ?? .zero)
            self.controller = controller
            controller.showWindows()
            NSApp.activate()
        }
    }

    private func present(_ error: any Error, title: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = (error as? any LocalizedError)?.recoverySuggestion ?? ""
        alert.runModal()
    }

    // MARK: Menu

    @objc func openFolder(_ sender: Any?) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.message = "Choose a folder of similar PDFs"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        load(url)
    }

    @objc func startOver(_ sender: Any?) { controller?.startOver() }
    @objc func undoLast(_ sender: Any?) { controller?.undo() }
    @objc func rehearse(_ sender: Any?) { controller?.rehearse() }
    @objc func showInvoices(_ sender: Any?) { controller?.invoicesWindow.reopen() }
    @objc func showLedger(_ sender: Any?) { controller?.ledgerWindow.reopen() }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action {
        case #selector(undoLast): controller?.desk.canUndo == true
        case #selector(rehearse): controller?.canRehearse == true
        default: true
        }
    }
}
