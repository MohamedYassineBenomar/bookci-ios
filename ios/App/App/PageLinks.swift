import UIKit
import WebKit
import Capacitor

/// Decides where a link of a page opens. Everything it does not answer itself goes on to the framework.
final class PageLinks: NSObject, WKNavigationDelegate, WKUIDelegate {
    private let framework: WebViewDelegationHandler
    private weak var screen: PagesViewController?

    init(framework: WebViewDelegationHandler, screen: PagesViewController) {
        self.framework = framework
        self.screen = screen
    }

    override func responds(to selector: Selector!) -> Bool {
        super.responds(to: selector) || framework.responds(to: selector)
    }

    override func forwardingTarget(for selector: Selector!) -> Any? {
        framework.responds(to: selector) ? framework : super.forwardingTarget(for: selector)
    }

    /// The site's "Log out" button leads to `https://localhost/index.html?logout=1`, the first page of the Android app.
    static func isFirstPage(_ url: URL) -> Bool {
        url.scheme == "https" && url.host == "localhost"
    }

    /// A page that was left for another one is no failure and must not bring up "No internet connection".
    static func wasOnlyLeft(_ error: Error) -> Bool {
        let error = error as NSError
        return (error.domain == NSURLErrorDomain && error.code == NSURLErrorCancelled)
            || (error.domain == "WebKitErrorDomain" && error.code == 102)
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
        if let url = navigationAction.request.url, Self.isFirstPage(url) {
            decisionHandler(.cancel)
            screen?.openFirstPage(query: url.query)
            return
        }
        framework.webView(webView, decidePolicyFor: navigationAction, decisionHandler: decisionHandler)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        guard !Self.wasOnlyLeft(error) else { return }
        framework.webView(webView, didFail: navigation, withError: error)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        guard !Self.wasOnlyLeft(error) else { return }
        framework.webView(webView, didFailProvisionalNavigation: navigation, withError: error)
    }

    /// Links that ask for a new window: BookCi's own pages (receipt, QR sheet, "Preview my business") open on a sheet
    /// inside the app, where the client or the owner is still known; everything else opens in Safari or its own app.
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        guard let url = navigationAction.request.url else { return nil }
        // "Open in the browser" on a receipt leads to the page that is already open.
        let samePage = url.path == webView.url?.path && url.host == webView.url?.host
        if let screen = screen, screen.isOwnPage(url), !samePage {
            screen.present(PageSheetController.sheet(for: navigationAction.request, over: screen), animated: true)
        } else {
            UIApplication.shared.open(url)
        }
        return nil
    }
}
