import Foundation
import AppKit
import Sparkle

struct GitHubRelease: Decodable {
    struct Asset: Decodable { let name: String }
    let tag_name: String
    let draft: Bool
    let prerelease: Bool
    let assets: [Asset]

    // GitHub's "latest" endpoint omits prereleases. Select by version, never
    // by creation date or by a download URL supplied in the release body.
    static func newest(in releases: [Self], current: String, beta: Int) -> String? {
        let compare = { (a: String, b: String) in a.compare(b, options: .numeric) == .orderedAscending }
        var stable: String?
        var next = beta
        for release in releases where !release.draft {
            let tag = release.tag_name
            let assets = Set(release.assets.map(\.name))
            guard assets.contains("appcast.xml"), assets.contains("Switcheroo-\(tag).zip") else { continue }
            if release.prerelease {
                let prefix = current + "-beta."
                if beta > 0, tag.hasPrefix(prefix), let n = Int(tag.dropFirst(prefix.count)),
                   tag == prefix + String(n), n > next { next = n }
            } else if tag.wholeMatch(of: #/[0-9]+\.[0-9]+\.[0-9]+/#) != nil,
                      compare(current, tag) || (beta > 0 && tag == current),
                      stable.map({ compare($0, tag) }) ?? true {
                stable = tag
            }
        }
        return stable ?? (next > beta ? "\(current)-beta.\(next)" : nil)
    }
}

@MainActor
final class Updates: NSObject, ObservableObject, SPUUpdaterDelegate {
    static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.0"
    static let beta = Bundle.main.object(forInfoDictionaryKey: "SwitcherooBeta") as? Int ?? 0
    static var displayVersion: String { beta > 0 ? "\(version) beta \(beta)" : version }
    static let repository = "https://github.com/cdevroe/switcheroo"
    @Published var automatic = UserDefaults.standard.object(forKey: "checkForReleases") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(automatic, forKey: "checkForReleases")
            if automatic { checkIfDue() }
        }
    }
    @Published private(set) var checking = false
    @Published var message: String?
    private var feed: String?
    private var controller: SPUStandardUpdaterController?

    func feedURLString(for updater: SPUUpdater) -> String? { feed }

    func checkIfDue() {
        let last = UserDefaults.standard.object(forKey: "lastReleaseCheck") as? Date ?? .distantPast
        if automatic && Date().timeIntervalSince(last) >= 86400 { check(manual: false) }
    }

    @objc func checkNow() { check(manual: true) }

    private func check(manual: Bool) {
        guard !checking else { return }
        if let updater = controller?.updater, updater.sessionInProgress {
            if manual && updater.canCheckForUpdates { updater.checkForUpdates() }
            return
        }
        checking = true
        message = nil
        Task {
            defer { checking = false }
            do {
                let url = URL(string: "https://api.github.com/repos/cdevroe/switcheroo/releases?per_page=100")!
                var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
                request.setValue("Switcheroo/\(Self.version)", forHTTPHeaderField: "User-Agent")
                let (data, response) = try await URLSession.shared.data(for: request)
                guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
                let releases = try JSONDecoder().decode([GitHubRelease].self, from: data)
                guard manual || automatic else { return }
                UserDefaults.standard.set(Date(), forKey: "lastReleaseCheck")
                guard let tag = GitHubRelease.newest(in: releases, current: Self.version, beta: Self.beta) else {
                    if manual { message = "Switcheroo \(Self.displayVersion) is up to date." }
                    return
                }
                feed = "\(Self.repository)/releases/download/\(tag)/appcast.xml"
                if controller == nil {
                    let driver = SPUStandardUpdaterController(startingUpdater: false, updaterDelegate: self, userDriverDelegate: nil)
                    try driver.updater.start()
                    controller = driver
                }
                if manual { controller?.updater.checkForUpdates() }
                else { controller?.updater.checkForUpdatesInBackground() }
            } catch {
                if manual { message = "Couldn’t check for updates. \(error.localizedDescription)" }
                else { UserDefaults.standard.set(Date().addingTimeInterval(-23 * 3600), forKey: "lastReleaseCheck") }
            }
        }
    }
}
