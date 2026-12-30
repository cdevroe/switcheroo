import Carbon
import OSLog
import AppKit
import SafariServices

struct SafariAccessRequired: LocalizedError {
    var errorDescription: String? { "Safari access is required to show profiles." }
}

struct RoutingError: LocalizedError {
    let detail: String
    let needsAutomation: Bool
    init(_ detail: String, needsAutomation: Bool = false) {
        self.detail = detail
        self.needsAutomation = needsAutomation
    }
    var errorDescription: String? { detail }
}

private extension AXUIElement {
    func attribute(_ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(self, name as CFString, &value) == .success else { return nil }
        return value
    }
    var children: [AXUIElement] { attribute("AXChildren") as? [AXUIElement] ?? [] }
    var label: String { attribute("AXTitle") as? String ?? "" }
    var entries: [AXUIElement] { children.first?.children ?? [] }
}

@MainActor
final class SafariRouter {
    nonisolated static let safariID = "com.apple.Safari"
    static let extensionID = (Bundle.main.bundleIdentifier ?? "") + ".Extension"
    nonisolated static let privateName = "Private Browsing"
    static func allowed(prompt: Bool = false) -> Bool {
        var options: [String: Any] = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: prompt]
        if #available(macOS 27.3, *) {
            options[kAXTrustedCheckOptionTargetBundleIdentifier as String] = safariID
        }
        return AXIsProcessTrustedWithOptions(options as CFDictionary)
    }

    private var safari: NSRunningApplication? {
        NSRunningApplication.runningApplications(withBundleIdentifier: Self.safariID).first
    }
    private var pairs = UserDefaults.standard.dictionary(forKey: "pairings") as? [String: String] ?? [:] {
        didSet { UserDefaults.standard.set(pairs, forKey: "pairings") }
    }
    private(set) var openProfiles: Set<String> = []
    func isPaired(_ name: String) -> Bool { pairs[name] != nil }
    func reset() { pairs = [:] }

    private let menu = SafariMenu()

    func discover() async throws -> [String] {
        if safari == nil {
            let config = NSWorkspace.OpenConfiguration()
            config.activates = false
            _ = try await NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: "/Applications/Safari.app"), configuration: config)
        }
        for _ in 0..<16 {
            guard let pid = safari?.processIdentifier else { throw RoutingError("Open Safari and refresh your profiles.") }
            let names = try await menu.names(pid: pid)
            if names.contains(where: { $0 != Self.privateName }) {
                pairs = pairs.filter { names.contains($0.key) }
                openProfiles = await menu.openProfiles(pid: pid).intersection(names).subtracting([Self.privateName])
                return names.filter { $0 != Self.privateName } + names.filter { $0 == Self.privateName }
            }
            try await Task.sleep(for: .milliseconds(125))
        }
        throw RoutingError("No profile commands found. Check Safari → File → New Window, create a second profile if needed, then refresh.")
    }

    private func script(_ source: String, argument: String? = nil) throws -> NSAppleEventDescriptor {
        guard let script = NSAppleScript(source: source) else { throw RoutingError("Couldn’t prepare the Safari request.") }
        var error: NSDictionary?
        let result: NSAppleEventDescriptor
        if let argument {
            let event = NSAppleEventDescriptor(eventClass: AEEventClass(kASAppleScriptSuite),
                                               eventID: AEEventID(kASSubroutineEvent), targetDescriptor: nil,
                                               returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID))
            event.setParam(.init(string: "navigate"), forKeyword: AEKeyword(keyASSubroutineName))
            let params = NSAppleEventDescriptor.list()
            params.insert(.init(string: argument), at: 1)
            event.setParam(params, forKeyword: AEKeyword(keyDirectObject))
            result = script.executeAppleEvent(event, error: &error)
        } else {
            result = script.executeAndReturnError(&error)
        }
        if let error {
            if (error[NSAppleScript.errorNumber] as? Int) == -1743 {
                throw RoutingError("Under Automation, expand Switcheroo and enable Safari. Then choose the profile again.", needsAutomation: true)
            }
            throw RoutingError("Safari didn’t confirm the target window. Check Safari before retrying.")
        }
        return result
    }

    private func windowIDs() throws -> [Int] {
        let list = try script("tell application id \"com.apple.Safari\" to get id of every window")
        return try (0..<list.numberOfItems).map { index in
            guard let item = list.atIndex(index + 1), item.int32Value > 0 else {
                throw RoutingError("Safari returned an unknown window ID. Please retry.")
            }
            return Int(item.int32Value)
        }
    }

    private func navigate(_ url: URL, window: Int, expected: String? = nil) throws {
        // Only the numeric ID and an internal UUID are inserted in the script.
        // The incoming URL is always passed as an Apple event parameter.
        let check = expected.map { "if URL of current tab of w is not \"\($0)\" then error number -128" } ?? ""
        _ = try script("""
        on navigate(destinationURL)
            tell application id "com.apple.Safari"
                set w to window id \(window)
                if id of front window is not \(window) then error number -128
                if (count of tabs of w) is 0 then error number -128
                \(check)
                set URL of current tab of w to destinationURL
            end tell
        end navigate
        """, argument: url.absoluteString)
    }

    // A toolbar handoff includes Safari's own profile UUID. Only associate
    // a fresh, active-page request with a stable, recognized Safari window.
    // Evaluate URL equality inside Safari so no other tab URLs are imported.
    func pairSource(_ ticket: Bridge.Ticket, profiles: [String]) async {
        guard ticket.kind == "pick", let id = ticket.profile, UUID(uuidString: id) != nil,
              let url = ticket.url, Bridge.web(url), abs(ticket.date.timeIntervalSinceNow) < 3,
              let pid = safari?.processIdentifier,
              let (key, name) = await menu.focusedProfile(pid: pid),
              name != Self.privateName, profiles.contains(name),
              pairs[name] == nil, !pairs.values.contains(id) else { return }
        let confirmed = try? script("""
        on navigate(sourceURL)
            tell application id "com.apple.Safari"
                considering case
                    return (URL of current tab of front window) is sourceURL
                end considering
            end tell
        end navigate
        """, argument: url.absoluteString)
        guard confirmed?.booleanValue == true, safari?.processIdentifier == pid,
              await menu.confirmWindow(name, key: key, pid: pid),
              abs(ticket.date.timeIntervalSinceNow) < 3 else { return }
        pairs[name] = id
    }

    private func notify(_ op: String, id: UUID) {
        SFSafariApplication.dispatchMessage(withName: op, toExtensionWithIdentifier: Self.extensionID,
                                             userInfo: ["op": op, "id": id.uuidString]) { _ in }
    }

    private func reuse(_ url: URL, name: String, bridge: Bridge) async throws -> Bool {
        guard let profile = pairs[name] else { return false }
        let request = Bridge.Ticket(kind: "route", profile: profile, url: url)
        try bridge.put(request)
        notify("route", id: request.id)
        for step in 0..<45 {
            try await Task.sleep(for: .milliseconds(50))
            let state = bridge.read(request.id)?.kind
            if state == "opened" {
                _ = bridge.remove(request.id)
                safari?.activate()
                return true
            }
            if step == 17, bridge.remove(request.id, route: true) { return false }
        }
        throw RoutingError("Safari didn’t confirm the tab. Check the chosen profile before retrying.")
    }

    // Check the exact window before and after reading its Apple event ID.
    // A focus change must never redirect a link into a different profile.
    private func reuseWindow(_ url: URL, name: String, pid: pid_t) async throws -> Bool {
        guard let key = await menu.raiseWindow(name, pid: pid) else { return false }
        safari?.activate()
        for _ in 0..<10 {
            try await Task.sleep(for: .milliseconds(50))
            guard await menu.confirmWindow(name, key: key, pid: pid) else { continue }
            guard let id = try windowIDs().first,
                  await menu.confirmWindow(name, key: key, pid: pid),
                  safari?.processIdentifier == pid else { return false }
            _ = try script("""
            on navigate(destinationURL)
                tell application id "com.apple.Safari"
                    if id of front window is not \(id) then error number -128
                    tell window id \(id)
                        set newTab to make new tab at end of tabs with properties {URL:destinationURL}
                        set current tab to newTab
                    end tell
                end tell
            end navigate
            """, argument: url.absoluteString)
            return true
        }
        return false
    }

    func open(_ url: URL, name: String, reuseWindows: Bool, useExtension: Bool, from source: Bridge.Ticket?) async throws {
        guard Bridge.web(url), let pid = safari?.processIdentifier else { throw RoutingError("Refresh Safari profiles and try again.") }
        guard try await menu.names(pid: pid).contains(name) else {
            throw RoutingError("This profile is no longer available. Refresh your profiles.")
        }
        let regular = reuseWindows && name != Self.privateName
        let bridge = regular && useExtension ? Bridge.shared : nil
        if regular, try await reuseWindow(url, name: name, pid: pid) {
            openProfiles.insert(name)
            if bridge != nil { finishMove(source, name: name) }
            return
        }
        if let bridge, try await reuse(url, name: name, bridge: bridge) {
            finishMove(source, name: name)
            return
        }
        let before = Set(try windowIDs())
        try await menu.press(name, pid: pid)
        safari?.activate()
        for _ in 0..<36 {
            try await Task.sleep(for: .milliseconds(90))
            let ids = try windowIDs()
            let added = Set(ids).subtracting(before)
            guard added.count <= 1 else { break }
            guard let window = added.first, ids.first == window else { continue }
            var expected: String?
            if let bridge, pairs[name] == nil {
                let ticket = Bridge.Ticket(kind: "pending")
                if (try? bridge.put(ticket)) != nil {
                    let marker = "about:blank#switcheroo-" + ticket.id.uuidString
                    try navigate(URL(string: marker)!, window: window)
                    expected = marker
                    for step in 0..<14 {
                        try await Task.sleep(for: .milliseconds(55))
                        if step == 0 || step == 6 { notify("pair", id: ticket.id) }
                        if let reply = bridge.read(ticket.id), reply.kind == "paired", let profile = reply.profile {
                            pairs = pairs.filter { $0.value != profile }
                            pairs[name] = profile
                            break
                        }
                    }
                    _ = bridge.remove(ticket.id)
                }
            }
            try navigate(url, window: window, expected: expected)
            if regular { openProfiles = await menu.openProfiles(pid: pid) }
            if expected != nil { finishMove(source, name: name) }
            return
        }
        throw RoutingError("Couldn’t identify one new Safari window. The link is still here.")
    }

    private func finishMove(_ source: Bridge.Ticket?, name: String) {
        guard var source, source.move, let original = source.profile, let other = pairs[name], other != original else { return }
        source.kind = "moved"
        source.url = nil
        if let bridge = Bridge.shared, (try? bridge.put(source)) != nil { notify("finish", id: source.id) }
    }
}

// Reading Safari's menu involves synchronous cross-process calls. Keep both
// the AX objects and any waits for Safari off the main actor.
private actor SafariMenu {
    // Read localized menu labels only. No private framework code or Safari databases.
    private static let labels: [String: String] = {
        let base = URL(fileURLWithPath: "/System/Library/PrivateFrameworks/Safari.framework/Resources")
        let languages = UserDefaults(suiteName: SafariRouter.safariID)?.stringArray(forKey: "AppleLanguages") ?? Locale.preferredLanguages
        let available = (try? FileManager.default.contentsOfDirectory(atPath: base.path)) ?? []
        let locales = available.filter { $0.hasSuffix(".lproj") }.map { String($0.dropLast(6)) }
        guard let locale = Bundle.preferredLocalizations(from: locales, forPreferences: languages).first,
              let data = try? Data(contentsOf: base.appendingPathComponent(locale + ".lproj/Localizable.strings")),
              let dict = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: String] else { return [:] }
        return dict
    }()

    // Limit inspection to Safari's window chrome. Never descend into tabs,
    // a web view or an accessibility element supplied by a site.
    private func windows(_ pid: pid_t) -> [AXUIElement] {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 1)
        return app.attribute(kAXWindowsAttribute) as? [AXUIElement] ?? []
    }

    private func windowKey(_ window: AXUIElement) -> UUID? {
        guard let identifier = window.attribute(kAXIdentifierAttribute) as? String,
              identifier.hasPrefix("SafariWindow?"),
              !identifier.lowercased().contains("private"),
              let value = URLComponents(string: identifier)?.queryItems?.first(where: { $0.name == "UUID" })?.value,
              window.attribute(kAXMinimizedAttribute) as? Bool == false else { return nil }
        return UUID(uuidString: value)
    }

    private func profile(_ window: AXUIElement) -> String? {
        let children = window.children
        guard let toolbar = children.first(where: { $0.attribute(kAXRoleAttribute) as? String == kAXToolbarRole }) else { return nil }
        for control in toolbar.children where control.attribute(kAXRoleAttribute) as? String == kAXMenuButtonRole {
            if let id = control.attribute(kAXIdentifierAttribute) as? String,
               let name = Routing.toolbarProfile(id) { return name }
        }
        // The sidebar is a sibling of the toolbar. Inspect just the first
        // row of Safari's LibraryView, never tabs or user-named groups.
        guard let outline = sidebar(in: children, depth: 4) else { return nil }
        let rows = outline.attribute(kAXRowsAttribute) as? [AXUIElement] ?? outline.children
        guard let row = rows.first, row.attribute(kAXRoleAttribute) as? String == kAXRowRole else {
            Self.log.info("No default sidebar row")
            return nil
        }
        let lines = sidebarLabels(row, depth: 4)
        let description = lines.joined(separator: "\n")
        for value in lines {
            if let profile = Routing.sidebarProfile(value: value, description: description) {
                return profile
            }
        }
        let defaultGroup = description.contains("Default")
        let count = description.contains("Tab")
        let separator = description.contains("—")
        Self.log.info("Unknown sidebar layout. Fields \(lines.count), default \(defaultGroup), count \(count), separator \(separator)")
        return nil
    }

    // On macOS 27 the row itself has no text. Its cells expose the
    // visible value and the default group description separately.
    private func sidebarLabels(_ item: AXUIElement, depth: Int) -> [String] {
        let fields = [kAXValueAttribute, kAXTitleAttribute, kAXDescriptionAttribute, kAXHelpAttribute]
        var lines = fields.compactMap { attribute -> String? in
            let raw = item.attribute(attribute)
            return raw as? String ?? (raw as? NSAttributedString)?.string
        }.flatMap { $0.components(separatedBy: .newlines) }
        if depth > 0 {
            for cell in item.children.prefix(12) {
                let role = cell.attribute(kAXRoleAttribute) as? String
                guard role != kAXRowRole, role != kAXOutlineRole, role != "AXWebArea" else { continue }
                lines += sidebarLabels(cell, depth: depth - 1)
            }
        }
        return lines
    }

    private static let log = Logger(subsystem: "com.andadinosaur.Switcheroo", category: "Windows")

    private func sidebar(in children: [AXUIElement], depth: Int) -> AXUIElement? {
        guard depth > 0 else { return nil }
        for item in children {
            switch item.attribute(kAXRoleAttribute) as? String {
            case kAXOutlineRole:
                if item.attribute(kAXIdentifierAttribute) as? String == "LibraryView" { return item }
            case kAXSplitGroupRole, kAXScrollAreaRole, kAXGroupRole:
                if let found = sidebar(in: item.children, depth: depth - 1) { return found }
            default: break
            }
        }
        return nil
    }

    func focusedProfile(pid: pid_t) -> (UUID, String)? {
        let app = AXUIElementCreateApplication(pid)
        guard let focused = app.attribute(kAXFocusedWindowAttribute),
              CFGetTypeID(focused) == AXUIElementGetTypeID() else { return nil }
        let window = focused as! AXUIElement
        guard let key = windowKey(window), let name = profile(window) else { return nil }
        return (key, name)
    }

    func openProfiles(pid: pid_t) -> Set<String> {
        Set(windows(pid).compactMap { windowKey($0) == nil ? nil : profile($0) })
    }

    func raiseWindow(_ name: String, pid: pid_t) -> UUID? {
        for window in windows(pid) {
            guard let key = windowKey(window), profile(window) == name else { continue }
            guard AXUIElementPerformAction(window, kAXRaiseAction as CFString) == .success else { return nil }
            return key
        }
        return nil
    }

    func confirmWindow(_ name: String, key: UUID, pid: pid_t) -> Bool {
        guard let (current, profile) = focusedProfile(pid: pid) else { return false }
        return current == key && profile == name
    }

    private func destinations(pid: pid_t) throws -> [(String, AXUIElement)] {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 1)
        // A scoped Ask First grant can require a real AX request before
        // the advisory trust check reports success.
        var value: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(app, kAXMenuBarAttribute as CFString, &value)
        if status == .apiDisabled { throw SafariAccessRequired() }
        guard status == .success, let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return [] }
        let menus = (value as! AXUIElement).children
        guard menus.count > 2 else { return [] }
        let file = menus[2].entries
        let template = Self.labels["New %@ Window"] ?? "New %@ Window"
        let privateTitle = Self.labels["New Private Window"] ?? "New Private Window"
        let windowTitle = Self.labels["file menu new window item"] ?? "New Window"
        let windowTitles = [windowTitle, Self.labels["New Window"] ?? "New Window"]
        var result: [(String, AXUIElement)] = []
        for item in file {
            let nested = windowTitles.contains(item.label) ? item.entries : []
            for target in nested.isEmpty ? [item] : nested {
                let title = target.label
                if title == privateTitle {
                    result.append((SafariRouter.privateName, target))
                } else if let name = Routing.profileName(title, template: template),
                          !nested.isEmpty || Int(target.attribute("AXMenuItemCmdChar") as? String ?? "") != nil {
                    result.append((name, target))
                }
            }
        }
        guard Set(result.map(\.0)).count == result.count else {
            throw RoutingError("Two Safari destinations share a name. Rename the duplicate profile and refresh.")
        }
        return result
    }

    func names(pid: pid_t) throws -> [String] {
        try destinations(pid: pid).map(\.0)
    }

    func press(_ name: String, pid: pid_t) throws {
        guard let target = try destinations(pid: pid).first(where: { $0.0 == name })?.1,
              AXUIElementPerformAction(target, kAXPressAction as CFString) == .success else {
            throw RoutingError("Safari couldn’t open the selected profile. Refresh and try again.")
        }
    }
}
