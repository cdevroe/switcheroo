import Foundation

let url = URL(string: "https://GITHUB.com/cdevroe/switcheroo?q=swift")!
let link = Link(url: url, source: "Mail", appID: "com.apple.mail")
let auto = Rule(site: "github.com", path: "/cdevroe/", app: "com.apple.mail", action: .open, profile: "Work")
let ask = Rule(site: "github.com")
let profiles = ["Home", "Work"]
func decision(_ value: Link, _ rules: [Rule]) -> Action {
    Routing.decision(value, rules: rules, profiles: profiles, previewFirst: true).action
}

assert(decision(link, [auto, ask]) == .open)
assert(decision(link, [ask, auto]) == .ask)
assert(decision(link, [Rule(site: link.host, action: .open, profile: "Retired")]) == .ask)
assert(decision(link, []) == .preview)
assert(decision(Link(url: url, forcePicker: true), [auto]) == .ask)
assert(decision(Link(url: URL(string: "https://example.com/new?token=abc")!), []) == .ask)
assert(!auto.matches(Link(url: url, appID: "com.apple.Safari")))
assert(!ask.matches(Link(url: URL(string: "https://github.com.evil.invalid/")!)))
let wild = Rule(site: "*.example.org")
assert(wild.matches(Link(url: URL(string: "https://a.example.org")!)))
assert(!wild.matches(Link(url: URL(string: "https://myexample.org")!)))
assert(!Rule().valid)
assert(!Bridge.web(URL(string: "javascript:alert(1)")!))
assert(!Bridge.web(URL(string: "https://name:pass@example.org")!))
assert(Routing.profileName("New My Work Window", template: "New %@ Window") == "My Work")
assert(Routing.profileName("Nouvelle fenêtre Perso", template: "Nouvelle fenêtre %@") == "Perso")
assert(Routing.profileName("New Window", template: "New %@ Window") == nil)
assert(Routing.toolbarProfile("TabGroupPickerButton?Profile=Good%20Migrations&Icon=card") == "Good Migrations")
assert(Routing.toolbarProfile("TabGroupPickerButton?Icon=x&Profile=C%2B%2B%20%26%20Me") == "C++ & Me")
assert(Routing.toolbarProfile("SafariWindow?Profile=Work") == nil)
assert(Routing.toolbarProfile("TabGroupPickerButton?Profile=Work&Profile=Home") == nil)
assert(Routing.toolbarProfile("TabGroupPickerButton?Profile=Work&IsPrivate=true") == nil)
assert(Routing.toolbarProfile("TabGroupPickerButton?Profile=") == nil)
let sidebar = "Default, Tab Group with 10 Tabs"
assert(Routing.sidebarProfile(value: "Personal — 10 Tabs", description: sidebar) == "Personal")
assert(Routing.sidebarProfile(value: "My — Work — 1 Tab", description: "Default, Tab Group with 1 Tab") == "My — Work")
assert(Routing.sidebarProfile(value: "Personal — 10 Tabs", description: "Tab Group with 10 Tabs") == nil)
assert(Routing.sidebarProfile(value: "Personal — 9 Tabs", description: sidebar) == nil)
assert(Routing.sidebarProfile(value: "Personal — Example Domain", description: sidebar) == nil)
assert(Routing.sidebarProfile(value: " — 10 Tabs", description: sidebar) == nil)
assert(Routing.sidebarProfile(value: "Personal — 10\u{a0}Tabs", description: "Personal\n" + sidebar) == "Personal")
let visit = Visit(url: url, source: link.source, appID: link.appID, outcome: "Opened in Work", choice: "Work")
let three = [visit, visit, visit]
assert(Routing.suggestion(link, visits: three, profiles: profiles) == "Work")
assert(Routing.suggestion(link, visits: [visit, visit], profiles: profiles) == nil)
assert(Routing.suggestion(Link(url: url), visits: three, profiles: profiles) == nil)
assert(Routing.retain(three, days: 0).isEmpty)
assert(Routing.retain(three, days: 1, now: Date().addingTimeInterval(86500)).isEmpty)
assert(Routing.retain(Array(repeating: visit, count: 510), days: 1).count == 500)
let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
defer { try? FileManager.default.removeItem(at: root) }
let bridge = Bridge(root: root)
var ticket = Bridge.Ticket(kind: "route", profile: "Work", url: url)
try bridge.put(ticket)
assert(bridge.read(ticket.id, route: true)?.url == url)
assert(bridge.remove(ticket.id, route: true))
var receipt = ticket
receipt.kind = "claimed"
receipt.url = nil
try bridge.put(receipt)
assert(!bridge.remove(ticket.id, route: true))
assert(bridge.read(ticket.id)?.kind == "claimed")
assert(bridge.remove(ticket.id))
ticket.date = Date().addingTimeInterval(-360)
try bridge.put(ticket)
assert(bridge.read(ticket.id, route: true) == nil)
bridge.purge()
assert(!FileManager.default.fileExists(atPath: root.appendingPathComponent(ticket.id.uuidString + ".route").path))
print("Routing, profile labels, privacy, history and handoff checks passed.")

let cafe = Visit(url: URL(string: "https://example.org/caf%C3%A9%20menu")!, source: "Chat",
                 appID: "org.example.chat", outcome: "Previewed", choice: "Personal")
let saved = [visit, cafe]
assert(Visit.search(saved, for: "   ").count == 2)
for count in 1..."github".count {
    assert(Visit.search(saved, for: String("github".prefix(count))).first?.id == visit.id)
}
assert(Visit.search(saved, for: "  MAIL  work swift ").map(\.id) == [visit.id])
assert(Visit.search(saved, for: "café MENU Personal org.example").map(\.id) == [cafe.id])
assert(Visit.search(saved, for: "chat work").isEmpty)
assert(Visit.search(saved, for: "preview").count == 1)
print("Live history search checks passed.")
