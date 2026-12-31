import SwiftUI
import WebKit

@MainActor
final class Preview: NSObject, ObservableObject, WKNavigationDelegate, WKUIDelegate {
    let web: WKWebView
    @Published var location: URL
    @Published var loading = true
    @Published var problem: String?
    private var observation: NSKeyValueObservation?
    init(_ url: URL) {
        location = url
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.preferences.javaScriptCanOpenWindowsAutomatically = false
        web = WKWebView(frame: .zero, configuration: config)
        super.init()
        web.allowsBackForwardNavigationGestures = true
        web.navigationDelegate = self
        web.uiDelegate = self
        observation = web.observe(\.url, options: .new) { [weak self] web, _ in
            guard let page = web.url, Bridge.web(page) else { return }
            Task { @MainActor in self?.location = page }
        }
        web.load(URLRequest(url: url))
    }

    func stop() {
        web.stopLoading()
        web.navigationDelegate = nil
        web.uiDelegate = nil
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = action.request.url, Bridge.web(url) || url.absoluteString == "about:blank" else {
            decisionHandler(.cancel)
            return
        }
        if action.targetFrame == nil {
            decisionHandler(.cancel)
            if action.navigationType == .linkActivated { webView.load(action.request) }
        } else { decisionHandler(.allow) }
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        problem = nil
        loading = true
    }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        loading = false
        if let url = webView.url, Bridge.web(url) { location = url }
    }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        if (error as NSError).code != NSURLErrorCancelled { problem = error.localizedDescription; loading = false }
    }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        self.webView(webView, didFailProvisionalNavigation: navigation, withError: error)
    }
}

struct WebContent: NSViewRepresentable {
    let web: WKWebView
    func makeNSView(context: Context) -> WKWebView { web }
    func updateNSView(_ view: WKWebView, context: Context) {}
}

struct PreviewView: View {
    @ObservedObject var preview: Preview
    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Button("Back", systemImage: "chevron.left") { preview.web.goBack() }.disabled(!preview.web.canGoBack)
                Button("Forward", systemImage: "chevron.right") { preview.web.goForward() }.disabled(!preview.web.canGoForward)
                Button("Reload", systemImage: "arrow.clockwise") { preview.web.reload() }
                Text(preview.location.absoluteString).font(.callout).lineLimit(1).truncationMode(.middle)
                Spacer()
                if preview.loading { ProgressView().controlSize(.small) }
                Label("Separate session", systemImage: "shield.lefthalf.filled").labelStyle(.titleAndIcon)
                    .font(.caption).foregroundStyle(.secondary)
            }.labelStyle(.iconOnly).buttonStyle(.borderless)
            WebContent(web: preview.web)
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .overlay {
                    if let problem = preview.problem {
                        ContentUnavailableView("Preview unavailable", systemImage: "globe", description: Text(problem))
                            .background(.regularMaterial)
                    }
                }
        }
    }
}
