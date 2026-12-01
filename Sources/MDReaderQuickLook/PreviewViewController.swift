import AppKit
import Quartz
import WebKit

/// Quick Look preview (Space in Finder) for .md files: the same Web/viewer.html as the
/// app, served by the same SchemeHandler from this extension's own Resources/web.
/// Read-only and minimal: no outline, no Copy buttons, links do nothing.
final class PreviewViewController: NSViewController, QLPreviewingController, WKNavigationDelegate,
                                   WKScriptMessageHandler {
    private var webView: WKWebView!
    private var pageReady = false
    private var pending: (text: String, dir: String, done: (Error?) -> Void)?

    override var nibName: NSNib.Name? { nil }

    override func loadView() {
        let config = WKWebViewConfiguration()
        config.setURLSchemeHandler(SchemeHandler(), forURLScheme: SchemeHandler.scheme)
        config.userContentController.add(WeakHandler(self), name: "mdr")
        let theme = Self.theme
        config.userContentController.addUserScript(WKUserScript(
            source: "document.documentElement.dataset.theme = '\(theme)';",
            injectionTime: .atDocumentStart, forMainFrameOnly: true))
        // The Copy button can't reach the pasteboard from here, so hide it.
        config.userContentController.addUserScript(WKUserScript(
            source: "document.head.insertAdjacentHTML('beforeend', '<style>.copy-btn{display:none}</style>');",
            injectionTime: .atDocumentEnd, forMainFrameOnly: true))

        webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = self
        webView.setValue(false, forKey: "drawsBackground")
        webView.underPageBackgroundColor = Self.background(theme)

        // The web view must sit inside a plain container: as the controller's own view it stays
        // blank in Quick Look. It is pinned to the safe area so the top of the page isn't hidden
        // under Quick Look's title bar.
        let box = NSView(frame: NSRect(x: 0, y: 0, width: 900, height: 700))
        box.wantsLayer = true
        box.layer?.backgroundColor = Self.background(theme).cgColor
        webView.translatesAutoresizingMaskIntoConstraints = false
        box.addSubview(webView)
        NSLayoutConstraint.activate([
            webView.topAnchor.constraint(equalTo: box.safeAreaLayoutGuide.topAnchor),
            webView.bottomAnchor.constraint(equalTo: box.bottomAnchor),
            webView.leadingAnchor.constraint(equalTo: box.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: box.trailingAnchor),
        ])
        view = box
        preferredContentSize = NSSize(width: 900, height: 700)
        webView.load(URLRequest(url: SchemeHandler.viewerURL))
    }

    // MARK: - QLPreviewingController

    func preparePreviewOfFile(at url: URL, completionHandler handler: @escaping (Error?) -> Void) {
        let data: Data
        do { data = try Data(contentsOf: url) } catch { return handler(error) }
        _ = view   // make sure the web view exists and is loading
        pending = (Self.decode(data), url.deletingLastPathComponent().path, handler)
        renderIfReady()
        // Never leave Quick Look hanging if the page fails to load: show whatever is there.
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak self] in self?.finish(nil) }
    }

    // MARK: - rendering

    private func renderIfReady() {
        guard pageReady, let job = pending else { return }
        // render() is async (it waits for Mermaid), so the handler runs once the page is complete.
        webView.callAsyncJavaScript("await MDR.render(md, dir, false)",
                                    arguments: ["md": job.text, "dir": job.dir],
                                    in: nil, in: .page) { [weak self] result in
            if case .failure(let error) = result { NSLog("MDReaderQuickLook render failed: \(error)") }
            self?.finish(nil)
        }
    }

    private func finish(_ error: Error?) {
        guard let job = pending else { return }
        pending = nil
        job.done(error)
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any], body["type"] as? String == "ready" else { return }
        pageReady = true
        renderIfReady()
    }

    // Only the bundled viewer may load; links and drops are ignored in a preview.
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        let url = action.request.url
        decisionHandler(url?.scheme == SchemeHandler.scheme && url?.host == "app" ? .allow : .cancel)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        NSLog("MDReaderQuickLook load failed: \(error)")
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        NSLog("MDReaderQuickLook load failed: \(error)")
    }

    // MARK: - helpers

    /// The theme picked in the app (View ▸ Theme), read from the app's preferences
    /// (allowed by the shared-preference entitlement). Dark, like the app, if unset.
    private static var theme: String {
        let t = UserDefaults(suiteName: "com.binhphuong-ab.mdreader")?.string(forKey: "theme") ?? ""
        return ["dark", "light", "paper"].contains(t) ? t : "dark"
    }

    /// Same values as Theme.background in the app and --bg in viewer.css.
    private static func background(_ theme: String) -> NSColor {
        switch theme {
        case "light": .white
        case "paper": NSColor(srgbRed: 0xf4 / 255.0, green: 0xec / 255.0, blue: 0xd8 / 255.0, alpha: 1)
        default: NSColor(srgbRed: 0x15 / 255.0, green: 0x17 / 255.0, blue: 0x1c / 255.0, alpha: 1)
        }
    }

    private static func decode(_ data: Data) -> String {
        if let s = String(data: data, encoding: .utf8) { return s }
        if let s = String(data: data, encoding: .utf16) { return s }
        return String(decoding: data, as: UTF8.self)
    }
}

/// WKUserContentController retains its handlers; this breaks the cycle.
private final class WeakHandler: NSObject, WKScriptMessageHandler {
    weak var target: WKScriptMessageHandler?
    init(_ target: WKScriptMessageHandler) { self.target = target }
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.userContentController(controller, didReceive: message)
    }
}
