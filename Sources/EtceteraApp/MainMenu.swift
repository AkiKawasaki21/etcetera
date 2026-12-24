import AppKit

enum MainMenu {
    static func make(target: AppDelegate) -> NSMenu {
        let menu = NSMenu()
        add("Etcetera", to: menu, items: [
            item("About Etcetera", #selector(NSApplication.orderFrontStandardAboutPanel(_:)), ""),
            .separator(),
            item("Hide Etcetera", #selector(NSApplication.hide(_:)), "h"),
            item("Quit Etcetera", #selector(NSApplication.terminate(_:)), "q"),
        ])
        add("File", to: menu, items: [
            item("Open Folder…", #selector(AppDelegate.openFolder(_:)), "o", target),
            item("Start Over", #selector(AppDelegate.startOver(_:)), "r", target),
            .separator(),
            item("Close", #selector(NSWindow.performClose(_:)), "w"),
        ])
        add("Edit", to: menu, items: [
            item("Undo", #selector(AppDelegate.undoLast(_:)), "z", target),
            .separator(),
            item("Copy", #selector(NSText.copy(_:)), "c"),
            item("Paste", #selector(NSText.paste(_:)), "v"),
            item("Select All", #selector(NSText.selectAll(_:)), "a"),
        ])
        add("Demo", to: menu, items: [
            item("Do the First Two for Me", #selector(AppDelegate.rehearse(_:)), "d", target)
        ])
        add("Window", to: menu, items: [
            item("Invoices", #selector(AppDelegate.showInvoices(_:)), "1", target),
            item("Ledger", #selector(AppDelegate.showLedger(_:)), "2", target),
        ])
        return menu
    }

    private static func add(_ title: String, to menu: NSMenu, items: [NSMenuItem]) {
        let submenu = NSMenu(title: title)
        items.forEach(submenu.addItem)
        let entry = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        entry.submenu = submenu
        menu.addItem(entry)
    }

    private static func item(_ title: String, _ action: Selector, _ key: String, _ target: AnyObject? = nil) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = target
        return item
    }
}
