import UIKit
import WebKit
import Capacitor

/// The app's screen: its own first page and BookCi's pages.
final class PagesViewController: CAPBridgeViewController {
    /// The web view keeps only a weak reference to it.
    private var links: PageLinks?

    override func capacitorDidLoad() {
        bridge?.registerPluginInstance(BookCiPlugin())
        guard let webView = webView, let framework = webView.navigationDelegate as? WebViewDelegationHandler else { return }

        // An iPhone has no back button: a swipe from the edge of the screen goes back.
        webView.allowsBackForwardNavigationGestures = true

        let links = PageLinks(framework: framework, screen: self)
        webView.navigationDelegate = links
        webView.uiDelegate = links
        self.links = links
    }

    /// True for BookCi's own pages (the hosts of `allowNavigation` in capacitor.config.json).
    func isOwnPage(_ url: URL) -> Bool {
        guard let host = url.host, let config = bridge?.config else { return false }
        return config.shouldAllowNavigation(to: host)
    }

    /// The first page of the app. `query` is what the site's "Log out" button sends along.
    func openFirstPage(query: String?) {
        guard let start = bridge?.config.localURL,
              var address = URLComponents(url: start.appendingPathComponent("index.html"), resolvingAgainstBaseURL: false) else { return }
        address.query = query
        if let url = address.url {
            webView?.load(URLRequest(url: url))
        }
    }
}
