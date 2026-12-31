import SwiftUI
import SafariServices

struct SafariAccessGuide: View {
    @ObservedObject var app: AppDelegate

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if #available(macOS 27.3, *) {
                Text("Allow Switcheroo to control Safari only").font(.headline)
                Text("1. In System & App Protection Override, click + → Switcheroo → Choose Apps.")
                Text("2. Click + → Safari → Add. Authenticate and click Done.")
                Text("Already listed? Double-click Switcheroo. For Safari, use Always or keep Ask First and click Check again.")
            } else {
                Text("Allow Switcheroo to read Safari’s profile menu").font(.headline)
                if #available(macOS 27, *) {
                    Text("In Device Control and Data Access, enable Switcheroo. Use + to add it from Applications if needed.")
                } else {
                    Text("In Accessibility, enable Switcheroo. Use + to add it from Applications if needed.")
                }
            }
            HStack {
                Button("Open Privacy & Security…") { app.openPrivacySettings() }
                    .buttonStyle(.borderedProminent)
                Button("Check again") { app.refresh() }
            }
        }
        .font(.callout)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct UpdateControls: View {
    @ObservedObject var updates: Updates

    var body: some View {
        HStack {
            Text("Version " + Updates.displayVersion).foregroundStyle(.secondary)
            Spacer()
            Button(updates.checking ? "Checking…" : "Check for Updates…") { updates.checkNow() }
                .disabled(updates.checking)
        }
        .alert("Software Update", isPresented: Binding(
            get: { updates.message != nil },
            set: { if !$0 { updates.message = nil } }
        )) {
            Button("OK") { updates.message = nil }
        } message: {
            Text(updates.message ?? "")
        }
    }
}

private struct HelpLink: View {
    let title: String
    let page: String
    var body: some View {
        Button(title) {
            let url = URL(string: Updates.repository + "/blob/main/docs/" + page + ".md")!
            // Opening the default browser would send the help link back to us.
            if let safari = NSWorkspace.shared.urlForApplication(withBundleIdentifier: SafariRouter.safariID) {
                NSWorkspace.shared.open([url], withApplicationAt: safari, configuration: NSWorkspace.OpenConfiguration(), completionHandler: nil)
            } else {
                NSWorkspace.shared.open(url)
            }
        }.buttonStyle(.link)
    }
}

struct SettingsView: View {
    @ObservedObject var app: AppDelegate
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var draft = Rule()
    @State private var query = ""
    @FocusState private var searching: Bool
    @State private var clearing = false
    @State private var extensionError: String?

    var body: some View {
        VStack(spacing: 0) {
            Picker("Section", selection: $app.tab) {
                ForEach(SectionTab.allCases, id: \.self) { Text($0.rawValue) }
            }.pickerStyle(.segmented).labelsHidden().frame(width: 296).padding(.vertical, 14)
            Divider()
            switch app.tab {
            case .general: general
            case .rules: rules
            case .history: history
            }
            Divider()
            HStack(spacing: 14) {
                HelpLink(title: "Getting Started", page: "getting-started")
                HelpLink(title: "User Guide", page: "guide")
                Divider().frame(height: 14)
                UpdateControls(updates: app.updates)
            }
            .font(.callout).padding(.horizontal, 18).padding(.vertical, 10)
        }
        .frame(minWidth: 590, minHeight: 480)
    }

    private var general: some View {
        Form {
            Section {
                HStack {
                    Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 44, height: 44)
                    VStack(alignment: .leading) {
                        Text("Switcheroo").font(.title2.bold())
                        Text(app.isDefault ? "Your default browser" : "Set as default to handle links from other apps.")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if !app.isDefault {
                        Button("Default browser…") {
                            if let url = URL(string: "x-apple.systempreferences:com.apple.Desktop-Settings.extension") {
                                NSWorkspace.shared.open(url)
                            }
                        }
                    }
                    Button("Try a link") { app.enqueue(URL(string: "https://example.com/")!, source: "Switcheroo") }
                }
                Picker("When a link arrives", selection: $app.mode) {
                    ForEach(["Picker first", "Preview first", "Automatic"], id: \.self) { Text($0) }
                }
                Text("Automatic previews only sites with a Preview rule. Previews contact the site using a separate session. Hold Option to always ask.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            Section("Appearance") {
                LabeledContent("Picker background") {
                    Picker("Picker background", selection: $app.appearance) {
                        ForEach(PickerAppearance.allCases, id: \.self) { Text($0.rawValue) }
                    }.labelsHidden().pickerStyle(.segmented).frame(width: 247)
                        .disabled(reduceTransparency)
                }
                if reduceTransparency {
                    Text("Reduce Transparency is on in macOS. The picker uses a solid background.")
                        .font(.callout).foregroundStyle(.secondary)
                }
            }
            Section("Software updates") {
                Toggle("Automatically check for updates", isOn: Binding(
                    get: { app.updates.automatic }, set: { app.updates.automatic = $0 }
                ))
                Text(Updates.beta > 0
                     ? "Check GitHub daily for newer betas of this version and stable releases. You choose when to install."
                     : "Check GitHub daily for stable releases. You choose when to install.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            Section("Safari profiles") {
                if !app.hasSafariAccess {
                    SafariAccessGuide(app: app).disabled(app.busy || app.scanning)
                } else {
                    HStack {
                        if app.scanning { ProgressView().controlSize(.small) }
                        Text(app.scanError ?? (app.scanning ? "Looking for profiles…" : "Safari access granted"))
                            .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        Spacer()
                        Button("Refresh") { app.refresh() }.disabled(app.scanning || app.busy)
                    }
                }
                ForEach(app.profiles, id: \.self) { name in
                    HStack {
                        ProfileIcon(name: name)
                        Text(name)
                        Spacer()
                        if app.router.isPaired(name) {
                            Label("Extension paired", systemImage: "link").foregroundStyle(.secondary)
                        } else if app.router.openProfiles.contains(name) {
                            Label("Window found", systemImage: "macwindow").foregroundStyle(.secondary)
                        }
                    }
                }
            }
            Section("Safari extension") {
                HStack {
                    Label(app.enabled ? "Enabled in Safari" : "Enable in each profile", systemImage: "puzzlepiece.extension")
                    Spacer()
                    Button("Safari Extensions…") {
                        SFSafariApplication.showPreferencesForExtension(withIdentifier: SafariRouter.extensionID) { error in
                            DispatchQueue.main.async { extensionError = error?.localizedDescription }
                        }
                    }
                }
                if let extensionError { Text(extensionError).foregroundStyle(.orange) }
                Toggle("Reuse matching Safari windows", isOn: $app.reuse)
                HStack {
                    Text("Links open in a new tab when Switcheroo can verify the profile. Otherwise it opens a new window.")
                        .font(.callout).foregroundStyle(.secondary)
                    Spacer()
                    Button("Reset pairing") { app.router.reset(); app.refresh() }
                }
            }
        }.formStyle(.grouped)
    }

    private var rules: some View {
        Form {
            Section("New rule") {
                TextField("Domain", text: $draft.site, prompt: Text("github.com or *.example.com"))
                TextField("Path prefix", text: $draft.path, prompt: Text("/organization/"))
                TextField("Source app ID", text: $draft.app, prompt: Text("com.apple.mail"))
                Picker("Action", selection: $draft.action) {
                    ForEach(Action.allCases, id: \.self) { Text($0.rawValue) }
                }
                if draft.action.needsProfile {
                    Picker("Profile", selection: $draft.profile) {
                        Text("Choose…").tag("")
                        ForEach(app.normal, id: \.self) { Text($0) }
                    }
                }
                HStack {
                    Text("Specify a domain or app. Leave other fields empty to match all.")
                        .font(.callout).foregroundStyle(.secondary)
                    Spacer()
                    Button("Add rule") {
                        guard app.editRules({ $0.append(draft) }) else { return }
                        if draft.action == .preview { app.mode = "Automatic" }
                        draft = Rule()
                    }.disabled(!draft.valid).buttonStyle(.borderedProminent)
                }
            }
            if let message = app.rulesError { Text(message).foregroundStyle(.orange) }
            Section("First matching rule wins") {
                if app.rules.isEmpty { Text("No rules yet. Hold Option when opening a link to bypass rules.").foregroundStyle(.secondary) }
                ForEach(app.rules) { rule in
                    HStack {
                        VStack(alignment: .leading) {
                            Text([rule.site + rule.path, rule.app].filter { !$0.isEmpty }.joined(separator: " · ")).lineLimit(1)
                            Text(rule.action.rawValue + (rule.action.needsProfile ? " · " + rule.profile : ""))
                                .font(.callout).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Move up", systemImage: "arrow.up") {
                            app.editRules { rules in
                                if let i = rules.firstIndex(where: { $0.id == rule.id }), i > 0 { rules.swapAt(i, i - 1) }
                            }
                        }.disabled(rule.id == app.rules.first?.id)
                        Button("Delete", systemImage: "trash") {
                            app.editRules { $0.removeAll { $0.id == rule.id } }
                        }
                    }.labelStyle(.iconOnly)
                }
            }
            Section("Command line") {
                LabeledContent("Manage rules from Terminal or a local AI agent") {
                    Button("Copy help command") {
                        guard let path = Bundle.main.executablePath else { return }
                        let escaped = path.replacingOccurrences(of: "'", with: "'\\''")
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString("'\(escaped)' rules --help", forType: .string)
                    }
                }
            }
        }.formStyle(.grouped)
    }

    private var history: some View {
        let filtered = Visit.search(app.visits, for: query)
        return VStack(spacing: 12) {
            HStack {
                Picker("Keep history", selection: $app.days) {
                    Text("Off").tag(0)
                    Text("24 hours").tag(1)
                    Text("7 days").tag(7)
                    Text("30 days").tag(30)
                }.frame(width: 230)
                Spacer()
                Button("Clear history…") { clearing = true }.disabled(app.visits.isEmpty)
            }
            Text("Saved locally, up to 500 links. After three matching choices, Switcheroo suggests that profile. Turning history off clears it.")
                .font(.callout).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
            TextField("Excluded domains, separated by commas", text: $app.exclusions)
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search links, apps, or profiles", text: $query)
                    .textFieldStyle(.plain).focused($searching)
                    .onExitCommand { query = "" }
                if !query.isEmpty {
                    Button("Clear search", systemImage: "xmark.circle.fill") {
                        query = ""
                        searching = true
                    }.labelStyle(.iconOnly).buttonStyle(.plain)
                }
                Text("\(filtered.count) of \(app.visits.count)")
                    .monospacedDigit().foregroundStyle(.secondary).font(.callout)
            }
            .padding(8).background(.quaternary, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(searching ? Color.accentColor : .clear, lineWidth: 2))
            .background(Button("Find") { searching = true }.keyboardShortcut("f").hidden())
            .onAppear { searching = true }
            List(filtered) { visit in
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(visit.url.absoluteString).lineLimit(1).truncationMode(.middle).help(visit.url.absoluteString)
                        Text("\(visit.source) · \(visit.outcome) · \(visit.date.formatted(date: .abbreviated, time: .shortened))")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Open", systemImage: "arrow.up.right") { app.enqueue(visit.url, source: "History") }
                    Button("Copy", systemImage: "doc.on.doc") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(visit.url.absoluteString, forType: .string)
                    }
                    Button("Rule", systemImage: "arrow.triangle.branch") {
                        draft = Rule(site: visit.url.host() ?? "", app: visit.appID)
                        app.tab = .rules
                    }
                    Button("Delete", systemImage: "trash") { app.visits.removeAll { $0.id == visit.id } }
                }.labelStyle(.iconOnly).buttonStyle(.borderless).padding(.vertical, 5)
            }
            .overlay {
                if filtered.isEmpty {
                    ContentUnavailableView(app.days == 0 ? "History is off" : (app.visits.isEmpty ? "No links yet" : "No matching links"), systemImage: "clock")
                }
            }
        }
        .padding()
        .confirmationDialog("Clear local history and suggestions?", isPresented: $clearing) {
            Button("Clear", role: .destructive) { app.visits = [] }
        }
    }
}
