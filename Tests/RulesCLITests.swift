import Foundation

@main
enum RulesCLITests {
    static func main() throws {
        let name = "SwitcherooTests." + UUID().uuidString
        let prefs = UserDefaults(suiteName: name)!
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        let store = RuleStore(defaults: prefs, directory: directory)
        defer {
            prefs.removePersistentDomain(forName: name)
            try? FileManager.default.removeItem(at: directory)
        }
        prefs.set(["Home", "Work"], forKey: "ruleProfiles")
        @discardableResult func run(_ args: String...) throws -> String {
            try RulesCLI.run(["rules"] + args, store: store)
        }
        func reject(_ args: [String]) {
            do {
                _ = try RulesCLI.run(["rules"] + args, store: store)
                fatalError("Invalid command succeeded")
            } catch { }
        }

        let propose = ["rules", "add", "--domain", "EXAMPLE.com", "--action", "suggest", "--profile", "Work"]
        _ = try RulesCLI.run(propose + ["--dry-run"], store: store)
        let empty = try store.read()
        precondition(empty.isEmpty)
        _ = try RulesCLI.run(propose, store: store)
        _ = try RulesCLI.run(propose, store: store)
        var rules = try store.read()
        precondition(rules.count == 1 && rules[0].site == "example.com")
        let id = rules[0].id.uuidString
        let test = try run("test", "https://example.com/somewhere")
        precondition(test.contains("Suggest profile") && test.contains(id))
        let secret = try run("test", "https://example.com/?token=secret")
        precondition(secret.contains("Always ask") && !secret.contains("secret"))
        reject(["add", "--action", "open", "--domain", "example.com", "--profile", "Home"])
        reject(["add", "--action", "suggest", "--domain", "work.org", "--profile", "Unknown"])
        reject(["add", "--domain", "https://bad", "--action", "ask"])
        reject(["add", "--domain", "*.com:8", "--action", "ask"])
        reject(["add", "--action", "ask"])
        reject(["add", "--action", "ask", "--domain", "bad.org", "--ap", "oops"])
        reject(["add", "--domain", "a.org", "--action", "preview"])
        reject(["remove", "unknown-id"])
        reject(["test", "file:///tmp/a"])
        try run("add", "--app", "org.mail", "--path", "/news/", "--action", "ask")
        rules = try store.read()
        let second = rules[1].id.uuidString
        try run("move", second, "1")
        let source = try run("test", "https://example.com/news/article", "--app", "org.mail")
        precondition(source.contains(second) && source.contains("Always ask"))
        try run("update", id, "--action", "open", "--profile", "Home")
        let edited = try run("test", "https://example.com/news/article")
        precondition(edited.contains("Open in profile") && edited.contains("Home") && edited.contains(id))
        try run("remove", second, "--dry-run")
        let unchanged = try store.read()
        precondition(unchanged.count == 2)
        try run("remove", second)
        try run("remove", id)
        prefs.set("Automatic", forKey: "mode")
        try run("add", "--action", "preview", "--domain", "*.example.org")
        let preview = try run("test", "https://www.example.org")
        precondition(preview.contains("Preview"))
        prefs.set("Preview first", forKey: "mode")
        let ask = try run("test", "https://www.example.org")
        precondition(ask.contains("Always ask"))
        let unmatched = try run("test", "https://example.org")
        precondition(unmatched.contains("Preview"))
        prefs.set(Data("invalid".utf8), forKey: "rules")
        reject(["add", "--domain", "new.org", "--action", "ask"])
        precondition(prefs.data(forKey: "rules") == Data("invalid".utf8))
        print("Rules CLI tests passed in isolated preferences.")
    }
}
