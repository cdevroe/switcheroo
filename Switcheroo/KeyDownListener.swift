import AppKit

extension AppDelegate {
    func consume(_ event: NSEvent) -> Bool {
        guard event.window is FloatingPanel, !busy else { return false }
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let key = event.charactersIgnoringModifiers ?? ""
        if event.keyCode == 53 || (flags.contains(.command) && key == "w") { dismiss(); return true }
        if flags.contains(.command) && key == "p" { togglePreview(); return true }
        // Leave typing, shortcuts and selection in the web view alone.
        if preview != nil && !flags.contains(.command) { return false }
        if flags.contains(.command) && key == "c" && preview == nil { copyLink(); return true }
        if let number = Int(key), (1...9).contains(number) { open(number - 1); return true }
        guard !flags.contains(.command), !flags.contains(.control), !flags.contains(.option) else { return false }
        switch event.keyCode {
        case 49: togglePreview()
        case 36, 76: open(selected)
        case 126, 125:
            let count = profiles.count
            if count > 0 { selected = (selected + (event.keyCode == 126 ? count - 1 : 1)) % count }
        default: return false
        }
        return true
    }
}
