import Foundation

struct Link: Identifiable {
    let id = UUID()
    let url: URL
    var source: String = "External link"
    var appID: String = ""
    var handoff: Bridge.Ticket?
    var forcePicker = false
    var host: String { url.host()?.lowercased() ?? "" }
    var sensitive: Bool {
        let text = url.absoluteString.removingPercentEncoding?.lowercased() ?? url.absoluteString.lowercased()
        return ["token", "login", "sign-in", "signin", "reset", "password", "magic", "verify", "oauth",
                "authenticate", "auth/", "invite", "signature=", "code=", "confirm", "apikey=", "unsubscribe"]
            .contains { text.contains($0) }
    }
}

enum Action: String, Codable, CaseIterable {
    case ask = "Always ask"
    case preview = "Preview"
    case suggest = "Suggest profile"
    case open = "Open in profile"
    var needsProfile: Bool { self == .open || self == .suggest }
}

struct Rule: Codable, Identifiable, Equatable {
    var id = UUID()
    var site = ""
    var path = ""
    var app = ""
    var action: Action = .ask
    var profile = ""

    var valid: Bool {
        (!site.isEmpty || !app.isEmpty) && !site.contains("/") && !site.contains(" ") &&
        (path.isEmpty || path.hasPrefix("/")) && (!action.needsProfile || !profile.isEmpty)
    }
    func matches(_ link: Link) -> Bool {
        guard valid, app.isEmpty || app.lowercased() == link.appID.lowercased() else { return false }
        let host = site.lowercased()
        if host.hasPrefix("*.") {
            guard link.host.hasSuffix(String(host.dropFirst())) else { return false }
        } else if !host.isEmpty && host != link.host { return false }
        return link.url.path(percentEncoded: true).hasPrefix(path)
    }
}

struct Visit: Codable, Identifiable {
    var id = UUID()
    let url: URL
    let source: String
    let appID: String
    let outcome: String
    var date = Date()
    var choice: String?

    static func search(_ visits: [Visit], for query: String) -> [Visit] {
        let terms = query.split(whereSeparator: { $0.isWhitespace })
        guard !terms.isEmpty else { return visits }
        return visits.filter { visit in
            let raw = visit.url.absoluteString
            let fields = [raw, raw.removingPercentEncoding ?? raw, visit.source, visit.appID,
                          visit.outcome, visit.choice ?? ""]
            return terms.allSatisfy { term in
                fields.contains { $0.localizedStandardContains(String(term)) }
            }
        }
    }
}

enum Routing {
    static func decision(_ link: Link, rules: [Rule], profiles: [String], mode: String) -> Rule {
        let choice = decision(link, rules: rules, profiles: profiles, previewFirst: mode == "Preview first")
        if choice.action == .preview && mode != "Automatic" && rules.contains(where: { $0.id == choice.id }) {
            return Rule()
        }
        return choice
    }

    static func decision(_ link: Link, rules: [Rule], profiles: [String], previewFirst: Bool) -> Rule {
        if link.forcePicker || link.handoff != nil || link.sensitive { return Rule() }
        if let match = rules.first(where: { $0.matches(link) }) {
            if match.action.needsProfile && !profiles.contains(match.profile) { return Rule() }
            return match
        }
        return Rule(action: previewFirst ? .preview : .ask)
    }

    static func suggestion(_ link: Link, visits: [Visit], profiles: [String]) -> String? {
        guard !link.sensitive && !link.forcePicker && link.handoff == nil else { return nil }
        let recent = visits.lazy.filter {
            $0.appID == link.appID && $0.url.host()?.lowercased() == link.host && $0.choice != nil
        }.prefix(3).compactMap(\.choice)
        guard recent.count == 3, Set(recent).count == 1, profiles.contains(recent[0]) else { return nil }
        return recent[0]
    }

    static func retain(_ visits: [Visit], days: Int, now: Date = Date()) -> [Visit] {
        guard days > 0 else { return [] }
        return Array(visits.filter { $0.date >= now.addingTimeInterval(-86400 * Double(days)) }.prefix(500))
    }

    // This is the identifier of Safari's toolbar control, never page content
    // or a window title. Reject ambiguous or unrecognized controls.
    static func toolbarProfile(_ identifier: String) -> String? {
        guard identifier.hasPrefix("TabGroupPickerButton?"),
              let fields = URLComponents(string: identifier)?.queryItems,
              !fields.contains(where: { $0.name.lowercased().contains("private") }) else { return nil }
        let names = fields.filter { $0.name == "Profile" }
        guard names.count == 1, let value = names.first?.value, !value.isEmpty else { return nil }
        return value
    }

    // With the sidebar visible Safari replaces the toolbar picker with
    // a built-in row such as “Personal — 10 Tabs”. Never use a tab title.
    static func sidebarProfile(value: String, description: String) -> String? {
        let label = value.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        guard let separator = label.range(of: " — ", options: .backwards),
              separator.lowerBound != label.startIndex else { return nil }
        let count = String(label[separator.upperBound...])
        guard count.range(of: #"^[0-9][0-9,]* Tabs?$"#, options: .regularExpression) != nil,
              description.components(separatedBy: .newlines).contains(where: {
                  $0.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
                      .hasPrefix("Default, Tab Group with " + count)
              }) else { return nil }
        guard let dash = value.lastIndex(of: "—") else { return nil }
        return value[..<dash].trimmingCharacters(in: .whitespaces)
    }

    static func profileName(_ title: String, template: String) -> String? {
        let parts = template.components(separatedBy: "%@")
        guard parts.count == 2, title.hasPrefix(parts[0]), title.hasSuffix(parts[1]),
              title.count > parts[0].count + parts[1].count else { return nil }
        return String(title.dropFirst(parts[0].count).dropLast(parts[1].count))
    }
}
