import AppKit

@main
@MainActor
enum SwitcherooApp {
    static func main() {
        let args = Array(CommandLine.arguments.dropFirst())
        let cli = (CommandLine.arguments[0] as NSString).lastPathComponent == "switcheroo"
        if cli || args.first.map({ !$0.hasPrefix("-") || ["--help", "-h"].contains($0) }) == true {
            do { print(try RulesCLI.run(args)) }
            catch {
                FileHandle.standardError.write(Data((error.localizedDescription + "\n").utf8))
                exit(2)
            }
            return
        }
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        let main = NSMenu()
        let appMenu = NSMenu()
        let application = main.addItem(withTitle: "Switcheroo", action: nil, keyEquivalent: "")
        application.submenu = appMenu
        appMenu.addItem(withTitle: "Settings…", action: #selector(AppDelegate.showSettings), keyEquivalent: ",").target = delegate
        appMenu.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        appMenu.addItem(withTitle: "Quit Switcheroo", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let edit = NSMenu(title: "Edit")
        main.addItem(withTitle: "Edit", action: nil, keyEquivalent: "").submenu = edit
        for (label, action, key) in [("Undo","undo:","z"), ("Cut","cut:","x"), ("Copy","copy:","c"),
                                     ("Paste","paste:","v"), ("Select All","selectAll:","a")] {
            edit.addItem(withTitle: label, action: Selector(action), keyEquivalent: key)
        }
        app.mainMenu = main
        withExtendedLifetime(delegate) { app.run() }
    }
}
