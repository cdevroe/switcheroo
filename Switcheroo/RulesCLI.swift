import Foundation

struct RuleError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

// Share the app's existing preferences. Serialize read-modify-write across
// processes and publish only a change signal, never rule or link contents.
struct RuleStore {
    static let changed = Notification.Name("com.andadinosaur.Switcheroo.rulesChanged")
    let defaults: UserDefaults
    let directory: URL

    init(defaults: UserDefaults = .standard, directory: URL? = nil) {
        self.defaults = defaults
        self.directory = directory ?? URL.applicationSupportDirectory
            .appendingPathComponent(Bundle.main.bundleIdentifier ?? "Switcheroo")
    }

    func read() throws -> [Rule] {
        guard let data = defaults.data(forKey: "rules") else {
            guard defaults.object(forKey: "rules") == nil else { throw RuleError("Unexpected rules format.") }
            return []
        }
        return try JSONDecoder().decode([Rule].self, from: data)
    }

    func edit(dryRun: Bool = false, _ change: (inout [Rule]) throws -> Void) throws -> [Rule] {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let fd = open(directory.appendingPathComponent("rules.lock").path, O_CREAT | O_RDWR | O_NOFOLLOW, 0o600)
        guard fd >= 0 else { throw RuleError("Cannot open the rule lock.") }
        defer { close(fd) }
        guard flock(fd, LOCK_EX | LOCK_NB) == 0 else { throw RuleError("Rules are being edited. Retry shortly.") }
        defaults.synchronize()
        let before = try read()
        var rules = before
        try change(&rules)
        if !dryRun && rules != before {
            defaults.set(try JSONEncoder().encode(rules), forKey: "rules")
            guard defaults.synchronize() else { throw RuleError("Could not save rules.") }
            DistributedNotificationCenter.default().postNotificationName(Self.changed, object: nil,
                                                                       userInfo: nil, deliverImmediately: true)
        }
        return rules
    }
}

enum RulesCLI {
    static let usage = """
    switcheroo profiles
    switcheroo rules list
    switcheroo rules test URL [--app BUNDLE_ID]
    switcheroo rules add --action ask|suggest|open|preview [filters] [--profile NAME]
    switcheroo rules update UUID [filters] [--action ACTION] [--profile NAME]
    switcheroo rules move UUID POSITION
    switcheroo rules remove UUID

    Filters  --domain HOST  --path /PREFIX  --app BUNDLE_ID
    Use a domain or app, or both. Quote wildcard hosts such as '*.example.org'.
    Positions start at 1. The first match wins. Use --dry-run on any edit.
    Commands return JSON. Edits identify rules by UUID and an identical add is a no-op.
    Profiles come from the last successful scan. Use Refresh in Switcheroo to rescan.
    Preview rules require Automatic mode. Test never opens a link or reads history.
    """

    static func run(_ args: [String], store: RuleStore = RuleStore()) throws -> String {
        if args.isEmpty || args == ["--help"] || args == ["-h"] || args == ["rules", "--help"] {
            return usage
        }
        let prefs = store.defaults
        let profiles = prefs.stringArray(forKey: "ruleProfiles") ?? []
        let mode = prefs.string(forKey: "mode") ?? "Picker first"
        if args == ["profiles"] { return try json(profiles) }
        guard args.first == "rules", args.count >= 2 else { throw RuleError("See switcheroo --help.") }
        let command = args[1]
        if args == ["rules", "list"] { return try json(store.read()) }
        var rest = args.dropFirst(2)
        if command == "test" {
            guard let raw = rest.popFirst(), let url = URL(string: raw), Bridge.web(url) else {
                throw RuleError("Supply an HTTP or HTTPS URL without credentials.")
            }
            let opts = try options(rest, allowed: ["--app"])
            let link = Link(url: url, appID: opts["--app"] ?? "")
            let rules = try store.read()
            let result = Routing.decision(link, rules: rules, profiles: profiles, mode: mode)
            var answer = ["action": result.action.rawValue, "profile": result.profile, "mode": mode]
            if link.sensitive { answer["reason"] = "Sensitive link" }
            else if let match = rules.first(where: { $0.matches(link) }) { answer["matchedRule"] = match.id.uuidString }
            else { answer["reason"] = "No matching rule" }
            return try json(answer)
        }
        let dry = rest.contains("--dry-run")
        if dry { rest = ArraySlice(rest.filter { $0 != "--dry-run" }) }
        guard ["add", "update", "remove", "move"].contains(command) else { throw RuleError("See switcheroo rules --help.") }
        let rules = try store.edit(dryRun: dry) { rules in
            var index = rules.endIndex
            if command != "add" {
                guard let raw = rest.popFirst(), let id = UUID(uuidString: raw),
                      let found = rules.firstIndex(where: { $0.id == id }) else {
                    throw RuleError("Unknown rule ID. Use switcheroo rules list.")
                }
                index = found
            }
            if command == "remove" {
                guard rest.isEmpty else { throw RuleError("Expected only a rule ID.") }
                rules.remove(at: index)
                return
            }
            if command == "move" {
                guard rest.count == 1, let value = rest.first, let position = Int(value),
                      position > 0, position <= rules.count else { throw RuleError("Invalid rule position.") }
                let rule = rules.remove(at: index)
                rules.insert(rule, at: position - 1)
                return
            }
            let opts = try options(rest, allowed: ["--domain", "--app", "--path", "--action", "--profile"])
            var rule = command == "add" ? Rule() : rules[index]
            guard !opts.isEmpty, command != "add" || opts["--action"] != nil else {
                throw RuleError("Specify rule changes and include --action for new rules.")
            }
            if let value = opts["--action"] {
                switch value {
                case "ask": rule.action = .ask
                case "suggest": rule.action = .suggest
                case "open": rule.action = .open
                case "preview": rule.action = .preview
                default: throw RuleError("Use ask, suggest, open or preview.")
                }
            }
            if let site = opts["--domain"] { rule.site = site.lowercased() }
            if let path = opts["--path"] { rule.path = path }
            if let source = opts["--app"] { rule.app = source }
            if rule.action.needsProfile {
                rule.profile = opts["--profile"] ?? rule.profile
                guard profiles.contains(rule.profile) else { throw RuleError("Choose a regular profile from switcheroo profiles.") }
            } else {
                guard opts["--profile"] == nil else { throw RuleError("Only suggest and open use a profile.") }
                rule.profile = ""
            }
            guard rule.valid, rule.site.isEmpty || validDomain(rule.site),
                  rule.app.isEmpty || rule.app.range(of: #"^[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+$"#, options: .regularExpression) != nil,
                  !rule.path.contains(where: { $0.isWhitespace || $0 == "?" || $0 == "#" }) else {
                throw RuleError("Use a hostname or bundle ID, with an optional encoded path beginning with /.")
            }
            if rule.action == .preview && mode != "Automatic" {
                throw RuleError("Set When a link arrives to Automatic before adding a preview rule.")
            }
            if let other = rules.first(where: {
                $0.id != rule.id && $0.site.lowercased() == rule.site.lowercased() &&
                    $0.app.lowercased() == rule.app.lowercased() && $0.path == rule.path
            }) {
                if command == "add", other.action == rule.action, other.profile == rule.profile { return }
                throw RuleError("Those filters already exist. Update rule \(other.id.uuidString).")
            }
            if command == "add" { rules.append(rule) } else { rules[index] = rule }
        }
        return try json(EditResult(dryRun: dry, rules: rules))
    }

    private struct EditResult: Encodable {
        let dryRun: Bool
        let rules: [Rule]
    }

    private static func validDomain(_ site: String) -> Bool {
        let host = site.hasPrefix("*.") ? String(site.dropFirst(2)) : site
        return !host.isEmpty && host.count <= 253 &&
            host.split(separator: ".", omittingEmptySubsequences: false).allSatisfy { label in
                !label.isEmpty && label.count <= 63 && !label.hasPrefix("-") && !label.hasSuffix("-") &&
                    label.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }
            }
    }

    private static func options(_ arguments: ArraySlice<String>, allowed: Set<String>) throws -> [String: String] {
        var args = arguments
        var result: [String: String] = [:]
        while let key = args.popFirst() {
            guard allowed.contains(key), result[key] == nil, let value = args.popFirst(), !value.hasPrefix("--") else {
                throw RuleError("Invalid, repeated or missing option. See switcheroo rules --help.")
            }
            result[key] = value
        }
        return result
    }

    private static func json<T: Encodable>(_ value: T) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return String(decoding: try encoder.encode(value), as: UTF8.self)
    }
}
