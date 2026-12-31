import Foundation

@main
enum ReleaseTests {
    static func main() throws {
        func release(_ tag: String, beta: Bool = false, draft: Bool = false, complete: Bool = true) -> GitHubRelease {
            GitHubRelease(tag_name: tag, draft: draft, prerelease: beta, assets:
                [.init(name: "appcast.xml"), .init(name: complete ? "Switcheroo-\(tag).zip" : "unrelated.zip")])
        }
        func newest(_ releases: [GitHubRelease], beta: Int = 1) -> String? {
            GitHubRelease.newest(in: releases, current: "2.0.0", beta: beta)
        }
        let ignore = [release("1.2.0"), release("2.0.0-beta.1", beta: true),
                      release("2.1.0-beta.1", beta: true), release("2.0.0-beta.9", beta: true, draft: true),
                      release("2.0.0-beta.5", beta: true, complete: false), release("2.0.0-beta.3"),
                      release("3.0.0/../bad"), release("2.0.0", beta: true)]
        let betas = ignore + [release("2.0.0-beta.10", beta: true), release("2.0.0-beta.2", beta: true)]
        precondition(newest(ignore) == nil)
        precondition(newest(betas) == "2.0.0-beta.10")
        precondition(newest(betas, beta: 0) == nil)
        precondition(newest([release("2.0.0")] + betas) == "2.0.0")
        precondition(newest([release("2.0.0")], beta: 0) == nil)
        precondition(newest([release("2.10.0"), release("2.9.0")], beta: 0) == "2.10.0")
        print("Release discovery and beta-to-stable checks passed.")
    }
}
