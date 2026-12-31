import AppKit
import Combine

// Exercise the real SafariServices callback boundary without requiring Safari
// access, changing settings, or visiting a website.
@main
struct ExtensionStatusTests {
    @MainActor
    static func main() {
        let app = AppDelegate()
        var published = [Bool]()
        let subscription = app.$enabled.dropFirst().sink { value in
            precondition(Thread.isMainThread, "Safari state published off the main thread")
            published.append(value)
        }
        let stale = app.extensionStatusReceiver()
        let current = app.extensionStatusReceiver()
        let finished = DispatchSemaphore(value: 0)
        DispatchQueue.global().async {
            current(true)
            current(true)
            stale(false)
            finished.signal()
        }
        // The background callback must be able to return even if the main
        // thread is busy with a UI event, and must not publish synchronously.
        precondition(finished.wait(timeout: .now() + 2) == .success)
        precondition(published.isEmpty)
        let deadline = Date().addingTimeInterval(2)
        while published.isEmpty && Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.01))
        }
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        precondition(published == [true] && app.enabled)
        subscription.cancel()
        print("Safari status callbacks run on the main thread and ignore stale or duplicate replies.")
    }
}
