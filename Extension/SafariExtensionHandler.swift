import SafariServices

final class SafariExtensionHandler: NSObject, NSExtensionRequestHandling {
    func beginRequest(with context: NSExtensionContext) {
        let item = NSExtensionItem()
        var result: [String: Any] = [:]
        defer {
            item.userInfo = [SFExtensionMessageKey: result]
            context.completeRequest(returningItems: [item])
        }
        guard let input = context.inputItems.first as? NSExtensionItem,
              let message = input.userInfo?[SFExtensionMessageKey] as? [String: Any],
              let bridge = Bridge.shared else { return }
        let profile = (input.userInfo?[SFExtensionProfileKey] as? UUID)?.uuidString
        let op = message["op"] as? String
        if op == "pick", let value = message["url"] as? String, let url = URL(string: value), Bridge.web(url) {
            bridge.purge()
            let ticket = Bridge.Ticket(kind: "pick", profile: profile, url: url, move: message["move"] as? Bool == true)
            guard (try? bridge.put(ticket)) != nil else { return }
            let app = Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            if let handoff = URL(string: "switcheroo://pick/" + ticket.id.uuidString) {
                NSWorkspace.shared.open([handoff], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration(), completionHandler: nil)
                result["id"] = ticket.id.uuidString
            }
            return
        }
        guard let raw = message["id"] as? String, let id = UUID(uuidString: raw),
              var ticket = bridge.read(id, route: op == "claim") else { return }
        switch (op, ticket.kind) {
        case ("pair", "pending") where profile != nil:
            guard bridge.remove(id) else { return }
            ticket.kind = "paired"
            ticket.profile = profile
            try? bridge.put(ticket)
        case ("claim", "route") where profile != nil && profile == ticket.profile:
            guard let url = ticket.url, bridge.remove(id, route: true) else { return }
            ticket.url = nil
            ticket.kind = "claimed"
            try? bridge.put(ticket)
            result["url"] = url.absoluteString
        case ("opened", "claimed") where profile == ticket.profile:
            ticket.kind = "opened"
            try? bridge.put(ticket)
        case ("status", "moved") where profile == ticket.profile:
            if bridge.remove(id) { result["close"] = true }
        default: break
        }
    }
}
