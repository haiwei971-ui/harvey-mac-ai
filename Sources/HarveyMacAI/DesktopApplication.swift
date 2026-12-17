import AppKit

/// The normal GUI launch and the disposable desktop harness run the same
/// delegate and menu setup. CLI invocations never create an NSApplication.
@MainActor
enum DesktopApplication {
    // NSApplication.delegate is weak. Own the controller for the entire GUI
    // process, including the interval when all windows are closed.
    static let delegate = TextService()

    static func run() {
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        app.delegate = delegate
        app.run()
    }

    static func installMenus(panel: PanelWindow) {
        let bar = NSMenu()
        func submenu(_ title: String) -> NSMenu {
            let item = bar.addItem(withTitle: title, action: nil, keyEquivalent: "")
            let menu = NSMenu(title: title)
            item.submenu = menu
            return menu
        }
        let app = submenu("Harvey Mac AI")
        app.addItem(withTitle: ui("About Harvey Mac AI", "关于 Harvey Mac AI"),
                    action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        app.addItem(.separator())
        app.addItem(withTitle: ui("Hide Harvey Mac AI", "隐藏 Harvey Mac AI"),
                    action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        app.addItem(withTitle: ui("Quit Harvey Mac AI", "退出 Harvey Mac AI"),
                    action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        let edit = submenu(ui("Edit", "编辑"))
        edit.addItem(withTitle: ui("Undo", "撤销"), action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: ui("Redo", "重做"), action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(.separator())
        edit.addItem(withTitle: ui("Cut", "剪切"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: ui("Copy", "拷贝"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: ui("Paste", "粘贴"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: ui("Select All", "全选"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")

        let windows = submenu(ui("Window", "窗口"))
        windows.addItem(withTitle: ui("Show Harvey Mac AI", "显示 Harvey Mac AI"),
                        action: #selector(PanelWindow.requestShow(_:)), keyEquivalent: "1").target = panel
        windows.addItem(withTitle: ui("Minimize", "最小化"),
                        action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windows.addItem(withTitle: ui("Close", "关闭"),
                        action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        NSApp.mainMenu = bar
        NSApp.windowsMenu = windows
    }
}
