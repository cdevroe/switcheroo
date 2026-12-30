import Foundation

// Short-lived, local messages between the signed app and its Safari extension.
// Each request is claimed exactly once. Never broadcast a URL to other profiles.
struct Bridge {
    struct Ticket: Codable {
        var id = UUID()
        var date = Date()
        var kind: String
        var profile: String?
        var url: URL?
        var move = false
    }

    static func web(_ url: URL) -> Bool {
        ["http", "https"].contains(url.scheme?.lowercased() ?? "") &&
        url.host?.isEmpty == false && url.user == nil && url.password == nil
    }

    static var shared: Bridge? {
        guard let name = Bundle.main.object(forInfoDictionaryKey: "RoutingGroup") as? String,
              let root = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: name) else { return nil }
        return Bridge(root: root)
    }

    let root: URL
    private func file(_ id: UUID, route: Bool) -> URL {
        root.appendingPathComponent(id.uuidString + (route ? ".route" : ".ticket"))
    }

    func put(_ ticket: Ticket) throws {
        try JSONEncoder().encode(ticket).write(to: file(ticket.id, route: ticket.kind == "route"), options: .atomic)
    }

    func read(_ id: UUID, route: Bool = false) -> Ticket? {
        guard let data = try? Data(contentsOf: file(id, route: route)), let ticket = try? JSONDecoder().decode(Ticket.self, from: data),
              ticket.id == id, abs(ticket.date.timeIntervalSinceNow) < 300 else { return nil }
        return ticket
    }

    // unlink is atomic. A timeout competing with a claim must never trigger two opens.
    func remove(_ id: UUID, route: Bool = false) -> Bool {
        do { try FileManager.default.removeItem(at: file(id, route: route)); return true } catch { return false }
    }

    func purge() {
        for url in (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        where ["route", "ticket"].contains(url.pathExtension) {
            let route = url.pathExtension == "route"
            if let id = UUID(uuidString: url.deletingPathExtension().lastPathComponent), read(id, route: route) == nil {
                _ = remove(id, route: route)
            }
        }
    }
}
