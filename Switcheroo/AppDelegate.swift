import SwiftUI
import SafariServices

enum SectionTab: String, CaseIterable {
    case general = "General", rules = "Rules", history = "History"
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, ObservableObject {
    let router = SafariRouter()
    let updates = Updates()
    private let defaults = UserDefaults.standard
    private var status: NSStatusItem?
    private var settings: NSWindow?
    private var panel: FloatingPanel?
    private var monitor: Any?
    private var processing = false
    private var auto = false
    private var didPreview = false
    private var initialLaunch = true
    private var accessCheck: Task<Void, Never>?
    private var statusRequest = 0
    private var returningFromSetup = false

    @Published var tab: SectionTab = .general
    @Published var profiles: [String] = []
    @Published var queue: [Link] = []
    @Published var error: String?
    @Published var scanError: String?
    @Published var selected = 0
    @Published var suggestion: String?
    @Published var busy = false
    @Published var scanning = false
    @Published var preview: Preview?
    @Published var enabled = false
    @Published var isDefault = false
    @Published var hasSafariAccess = SafariRouter.allowed()
    @Published var needsAutomation = false
    private let ruleStore = RuleStore()
    @Published private(set) var rules = [Rule]()
    @Published var rulesError: String?

    @objc private func reloadRules() {
        do {
            let latest = try ruleStore.read()
            if rules != latest { rules = latest }
        } catch { rulesError = error.localizedDescription }
    }

    @discardableResult
    func editRules(_ change: (inout [Rule]) -> Void) -> Bool {
        do {
            rules = try ruleStore.edit(change)
            rulesError = nil
            return true
        } catch {
            rulesError = error.localizedDescription
            return false
        }
    }
    @Published var visits = [Visit]() {
        didSet {
            if visits.isEmpty { defaults.removeObject(forKey: "visits") }
            else { defaults.set(try? JSONEncoder().encode(visits), forKey: "visits") }
        }
    }
    @Published var days = 0 {
        didSet { defaults.set(days, forKey: "days"); prune() }
    }
    @Published var mode = "Picker first" {
        didSet { defaults.set(mode, forKey: "mode") }
    }
    @Published var appearance: PickerAppearance = .regular {
        didSet { defaults.set(appearance.rawValue, forKey: "pickerAppearance") }
    }
    @Published var reuse = true {
        didSet { defaults.set(reuse, forKey: "reuse") }
    }
    @Published var exclusions = "" {
        didSet { defaults.set(exclusions, forKey: "exclusions"); prune() }
    }

    var current: Link? { queue.first }
    var destination: URL? { preview?.location ?? current?.url }
    var normal: [String] { profiles.filter { $0 != SafariRouter.privateName } }

    override init() {
        super.init()
        let prefs = UserDefaults.standard
        reloadRules()
        let saved = (try? JSONDecoder().decode([Visit].self, from: prefs.data(forKey: "visits") ?? Data())) ?? []
        days = prefs.integer(forKey: "days")
        mode = prefs.string(forKey: "mode") ?? mode
        exclusions = prefs.string(forKey: "exclusions") ?? ""
        appearance = PickerAppearance(rawValue: prefs.string(forKey: "pickerAppearance") ?? "") ?? .regular
        reuse = prefs.object(forKey: "reuse") as? Bool ?? true
        visits = Routing.retain(saved, days: days)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(rulesChanged(_:)),
                                                           name: RuleStore.changed, object: nil)
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "arrow.triangle.swap", accessibilityDescription: "Switcheroo")
        let menu = NSMenu()
        for (title, action) in [("Open Clipboard Link", #selector(clipboard)), ("History…", #selector(history)),
                                ("Settings…", #selector(showSettings)), ("Check for Updates…", #selector(checkForUpdates)),
                                ("Quit Switcheroo", #selector(quit))] {
            menu.addItem(withTitle: title, action: action, keyEquivalent: "").target = self
        }
        item.menu = menu
        status = item
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            self?.consume(event) == true ? nil : event
        }
        updates.checkIfDue()
        Bridge.shared?.purge()
        prune()
        Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.prune(); self?.updates.checkIfDue(); Bridge.shared?.purge() }
        }
        updateStatus()
        initialLaunch = false
        if queue.isEmpty { showSettings() } else { process() }
    }

    @objc private func checkForUpdates() {
        showSettings()
        updates.checkNow()
    }

    @objc nonisolated private func rulesChanged(_ notification: Notification) {
        Task { @MainActor [weak self] in self?.reloadRules() }
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        reloadRules()
        updateStatus()
        panel?.level = .floating
        if settings?.isVisible == true || panel?.isVisible == true {
            if profiles.isEmpty && (hasSafariAccess || returningFromSetup) { refresh() }
        }
        returningFromSetup = false
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if current != nil { showPicker() } else { showSettings() }
        return true
    }

    func updateStatus() {
        isDefault = NSWorkspace.shared.urlForApplication(toOpen: URL(string: "https://example.com")!)?
            .standardizedFileURL == Bundle.main.bundleURL.standardizedFileURL
        if profiles.isEmpty { hasSafariAccess = SafariRouter.allowed() }
        let receive = extensionStatusReceiver()
        SFSafariExtensionManager.getStateOfSafariExtension(withIdentifier: SafariRouter.extensionID) { state, _ in
            receive(state?.isEnabled == true)
        }
    }

    // SafariServices can reply on its XPC queue. Only a Bool crosses to the
    // main actor. Publishing from the XPC queue can deadlock SwiftUI during a click.
    func extensionStatusReceiver() -> @Sendable (Bool) -> Void {
        statusRequest += 1
        let request = statusRequest
        return { [weak self] value in
            Task { @MainActor in
                guard let self, request == self.statusRequest, self.enabled != value else { return }
                self.enabled = value
            }
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        let pid = NSAppleEventManager.shared().currentAppleEvent?.attributeDescriptor(forKeyword: AEKeyword(keySenderPIDAttr))?.int32Value
        let sender = pid.flatMap { NSRunningApplication(processIdentifier: $0) }
        let force = NSEvent.modifierFlags.contains(.option)
        for url in urls {
            if url.scheme == "switcheroo", url.host == "pick", let id = UUID(uuidString: url.lastPathComponent),
               let bridge = Bridge.shared, let ticket = bridge.read(id), ticket.kind == "pick",
               let web = ticket.url, Bridge.web(web), bridge.remove(id) {
                queue.append(Link(url: web, source: "Safari", appID: SafariRouter.safariID, handoff: ticket))
            } else if Bridge.web(url) {
                queue.append(Link(url: url, source: sender?.localizedName ?? "External link",
                                  appID: sender?.bundleIdentifier ?? "", forcePicker: force))
            }
        }
        if !initialLaunch { process() }
    }

    @objc func quit() { NSApp.terminate(nil) }
    @objc func history() { present(.history) }
    @objc func showSettings() { present(.general) }
    @objc func clipboard() {
        guard let text = NSPasteboard.general.string(forType: .string),
              let url = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)), Bridge.web(url) else {
            NSSound.beep()
            return
        }
        enqueue(url, source: "Clipboard")
    }

    func enqueue(_ url: URL, source: String) {
        queue.append(Link(url: url, source: source, forcePicker: true))
        process()
    }

    private func present(_ section: SectionTab) {
        tab = section
        if settings == nil {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 640, height: 550),
                                  styleMask: [.titled, .closable, .miniaturizable, .resizable],
                                  backing: .buffered, defer: false)
            window.title = "Switcheroo"
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: SettingsView(app: self))
            window.contentMinSize = NSSize(width: 590, height: 480)
            window.center()
            settings = window
        }
        NSApp.activate()
        settings?.makeKeyAndOrderFront(nil)
        updateStatus()
        if hasSafariAccess && !busy { refresh() }
    }

    func refresh() {
        guard !scanning, !busy else { return }
        updateStatus()
        Task { await scan(requestAccess: true) }
    }

    func openPrivacySettings(automation: Bool = false) {
        if !automation {
            if SafariRouter.allowed(prompt: true) {
                refresh()
                return
            }
            returningFromSetup = true
            watchAccess()
        }
        // Don't leave the floating picker on top of the system consent sheet.
        panel?.level = .normal
        let section = automation ? "Privacy_Automation" : "Privacy_Accessibility"
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?" + section),
           NSWorkspace.shared.open(url) { return }
        panel?.level = .floating
        scanError = "Open System Settings → Privacy & Security manually."
    }

    private func watchAccess() {
        accessCheck?.cancel()
        accessCheck = Task { [weak self] in
            for _ in 0..<120 {
                do { try await Task.sleep(for: .seconds(1)) } catch { return }
                guard let self, !self.hasSafariAccess else { return }
                if !self.busy && !self.scanning && SafariRouter.allowed() {
                    self.refresh()
                    return
                }
            }
        }
    }

    private func scan(requestAccess: Bool = false) async {
        if scanning {
            while scanning { try? await Task.sleep(for: .milliseconds(50)) }
            return
        }
        scanning = true
        scanError = nil
        defer { scanning = false }
        let trusted = SafariRouter.allowed()
        guard trusted || requestAccess || !profiles.isEmpty else {
            hasSafariAccess = false
            return
        }
        if !trusted && requestAccess {
            _ = SafariRouter.allowed(prompt: true)
            watchAccess()
        }
        let old = profiles.indices.contains(selected) ? profiles[selected] : nil
        do {
            profiles = try await router.discover()
            if defaults.stringArray(forKey: "ruleProfiles") != normal {
                defaults.set(normal, forKey: "ruleProfiles")
            }
            hasSafariAccess = true
            accessCheck?.cancel()
        } catch is SafariAccessRequired {
            hasSafariAccess = false
            profiles = []
        } catch {
            profiles = []
            hasSafariAccess = SafariRouter.allowed()
            if hasSafariAccess { scanError = error.localizedDescription }
        }
        selected = old.flatMap { profiles.firstIndex(of: $0) } ?? 0
    }

    private func process() {
        guard let link = current else { return }
        if processing {
            if !busy { showPicker() }
            return
        }
        processing = true
        busy = true
        selected = 0
        suggestion = nil
        error = nil
        needsAutomation = false
        auto = false
        didPreview = false
        Task {
            await scan()
            if reuse, let ticket = link.handoff {
                await router.pairSource(ticket, profiles: normal)
            }
            guard current?.id == link.id else { return }
            busy = false
            reloadRules()
            let rule = Routing.decision(link, rules: rules, profiles: normal, mode: mode)
            if rule.action == .open, let index = profiles.firstIndex(of: rule.profile) {
                auto = true
                open(index)
                return
            }
            if rule.action == .suggest { suggestion = rule.profile }
            else if !rules.contains(where: { $0.matches(link) }) && !excluded(link.url) {
                suggestion = Routing.suggestion(link, visits: visits, profiles: normal)
            }
            selected = suggestion.flatMap { profiles.firstIndex(of: $0) } ?? 0
            if rule.action == .preview { togglePreview() }
            else { showPicker() }
        }
    }

    private func showPicker() {
        guard current != nil else { return }
        if panel == nil { panel = FloatingPanel(app: self) }
        panel?.present(expanded: preview != nil)
    }

    func togglePreview() {
        guard let link = current, !busy else { return }
        if preview == nil {
            preview = Preview(link.url)
            didPreview = true
        } else {
            preview?.stop()
            preview = nil
        }
        showPicker()
    }

    func copyLink() {
        guard let url = destination else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(url.absoluteString, forType: .string)
    }

    func openNormally() {
        guard let url = destination, let link = current, !busy else { return }
        busy = true
        Task {
            do {
                _ = try await NSWorkspace.shared.open([url], withApplicationAt: URL(fileURLWithPath: "/Applications/Safari.app"),
                                                      configuration: NSWorkspace.OpenConfiguration())
                busy = false
                record(link, url: url, outcome: "Opened by Safari")
                advance()
            } catch {
                busy = false
                self.error = error.localizedDescription
            }
        }
    }

    func open(_ index: Int) {
        guard let link = current, let url = destination, profiles.indices.contains(index), !busy, !scanning else { return }
        let name = profiles[index]
        busy = true
        error = nil
        needsAutomation = false
        panel?.orderOut(nil)
        Task {
            do {
                try await router.open(url, name: name, reuseWindows: reuse, useExtension: enabled,
                                      from: link.url == url ? link.handoff : nil)
                busy = false
                if name != SafariRouter.privateName {
                    record(link, url: url, outcome: "Opened in \(name)", choice: auto ? nil : name)
                }
                advance()
            } catch {
                busy = false
                auto = false
                needsAutomation = (error as? RoutingError)?.needsAutomation == true
                if error is SafariAccessRequired {
                    hasSafariAccess = false
                    profiles = []
                } else {
                    self.error = error.localizedDescription
                }
                showPicker()
            }
        }
    }

    func dismiss() {
        guard !busy, let link = current else { return }
        record(link, url: link.url, outcome: didPreview ? "Previewed" : "Dismissed")
        advance()
    }

    private func advance() {
        panel?.orderOut(nil)
        panel = nil
        preview?.stop()
        preview = nil
        queue.removeFirst()
        processing = false
        process()
    }

    private func excluded(_ url: URL) -> Bool {
        let host = url.host()?.lowercased() ?? ""
        return exclusions.lowercased().split(separator: ",").contains {
            let value = $0.trimmingCharacters(in: .whitespacesAndNewlines)
            return host == value || host.hasSuffix("." + value)
        }
    }

    private func prune() {
        visits = Routing.retain(visits, days: days).filter { !excluded($0.url) }
    }
    private func record(_ link: Link, url: URL, outcome: String, choice: String? = nil) {
        guard days > 0, !link.sensitive, !Link(url: url).sensitive, !excluded(link.url), !excluded(url) else { return }
        let visit = Visit(url: url, source: link.source, appID: link.appID, outcome: outcome, choice: choice)
        visits = Routing.retain([visit] + visits, days: days)
    }
}
