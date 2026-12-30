import SwiftUI
import SafariServices

enum SectionTab: String, CaseIterable {
    case general = "General", rules = "Rules", history = "History"
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, ObservableObject {
    let router = SafariRouter()
    private let defaults = UserDefaults.standard
    private var status: NSStatusItem?
    private var settings: NSWindow?
    private var panel: FloatingPanel?
    private var monitor: Any?
    private var processing = false
    private var auto = false
    private var didPreview = false
    private var initialLaunch = true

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
    @Published var rules = [Rule]() {
        didSet { defaults.set(try? JSONEncoder().encode(rules), forKey: "rules") }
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
        rules = (try? JSONDecoder().decode([Rule].self, from: prefs.data(forKey: "rules") ?? Data())) ?? []
        let saved = (try? JSONDecoder().decode([Visit].self, from: prefs.data(forKey: "visits") ?? Data())) ?? []
        days = prefs.integer(forKey: "days")
        mode = prefs.string(forKey: "mode") ?? mode
        exclusions = prefs.string(forKey: "exclusions") ?? ""
        reuse = prefs.object(forKey: "reuse") as? Bool ?? true
        visits = Routing.retain(saved, days: days)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "arrow.triangle.swap", accessibilityDescription: "Switcheroo")
        let menu = NSMenu()
        for (title, action) in [("Open Clipboard Link", #selector(clipboard)), ("History…", #selector(history)),
                                ("Settings…", #selector(showSettings)), ("Quit Switcheroo", #selector(quit))] {
            menu.addItem(withTitle: title, action: action, keyEquivalent: "").target = self
        }
        item.menu = menu
        status = item
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            self?.consume(event) == true ? nil : event
        }
        Bridge.shared?.purge()
        prune()
        Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.prune(); Bridge.shared?.purge() }
        }
        updateStatus()
        initialLaunch = false
        if queue.isEmpty { showSettings() } else { process() }
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        updateStatus()
        if (settings?.isVisible == true || panel?.isVisible == true) && profiles.isEmpty && SafariRouter.allowed() { refresh() }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if current != nil { showPicker() } else { showSettings() }
        return true
    }

    func updateStatus() {
        isDefault = NSWorkspace.shared.urlForApplication(toOpen: URL(string: "https://example.com")!)?
            .standardizedFileURL == Bundle.main.bundleURL.standardizedFileURL
        SFSafariExtensionManager.getStateOfSafariExtension(withIdentifier: SafariRouter.extensionID) { [weak self] state, _ in
            self?.enabled = state?.isEnabled == true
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
        if SafariRouter.allowed() && !busy { refresh() }
    }

    func refresh(prompt: Bool = false) {
        guard !scanning, !busy else { return }
        if prompt && !SafariRouter.allowed(prompt: true) {
            scanError = "In Privacy & Security, allow Switcheroo to control Safari. Then refresh here."
            return
        }
        Task { await scan() }
    }

    private func scan() async {
        if scanning {
            while scanning { try? await Task.sleep(for: .milliseconds(50)) }
            return
        }
        scanning = true
        scanError = nil
        let old = profiles.indices.contains(selected) ? profiles[selected] : nil
        do { profiles = try await router.discover() }
        catch { profiles = []; scanError = error.localizedDescription }
        selected = old.flatMap { profiles.firstIndex(of: $0) } ?? 0
        scanning = false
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
        auto = false
        didPreview = false
        Task {
            await scan()
            guard current?.id == link.id else { return }
            busy = false
            let activeRules = rules.map { rule in
                rule.action == .preview && mode != "Automatic"
                    ? Rule(site: rule.site, path: rule.path, app: rule.app) : rule
            }
            let rule = Routing.decision(link, rules: activeRules, profiles: normal, previewFirst: mode == "Preview first")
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
        panel?.orderOut(nil)
        Task {
            do {
                try await router.open(url, name: name, useExtension: reuse && enabled,
                                      from: link.url == url ? link.handoff : nil)
                busy = false
                if name != SafariRouter.privateName {
                    record(link, url: url, outcome: "Opened in \(name)", choice: auto ? nil : name)
                }
                advance()
            } catch {
                busy = false
                auto = false
                self.error = error.localizedDescription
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
