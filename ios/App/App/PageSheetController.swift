import UIKit
import WebKit

/// A page of BookCi on a sheet over the current one: receipts, QR sheets to print, "Preview my business".
/// Its share button prints, saves or sends the document as a PDF.
final class PageSheetController: UIViewController, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
    private let request: URLRequest
    private weak var screen: PagesViewController?
    private var webView: WKWebView!
    private var isPDF = false
    private var titleWatch: NSKeyValueObservation?
    private let wait = UIActivityIndicatorView(style: .large)
    private lazy var shareButton = UIBarButtonItem(barButtonSystemItem: .action, target: self, action: #selector(share))

    static func sheet(for request: URLRequest, over screen: PagesViewController) -> UIViewController {
        UINavigationController(rootViewController: PageSheetController(request: request, screen: screen))
    }

    private init(request: URLRequest, screen: PagesViewController) {
        self.request = request
        self.screen = screen
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        navigationItem.leftBarButtonItem = UIBarButtonItem(barButtonSystemItem: .close, target: self, action: #selector(close))
        navigationItem.rightBarButtonItem = shareButton
        shareButton.isEnabled = false

        // The same cookies as the pages under it, so that the owner need not unlock the dashboard again.
        let configuration = WKWebViewConfiguration()
        configuration.applicationNameForUserAgent = screen?.webView?.configuration.applicationNameForUserAgent
        // A page's own "Print" button does nothing in a web view of the iPhone: it opens the share sheet too.
        configuration.userContentController.addUserScript(WKUserScript(
            source: "window.print = function () { window.webkit.messageHandlers.print.postMessage(''); };",
            injectionTime: .atDocumentStart, forMainFrameOnly: true))
        configuration.userContentController.add(self, name: "print")
        webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsBackForwardNavigationGestures = true

        for part in [webView!, wait] as [UIView] {
            part.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(part)
        }
        NSLayoutConstraint.activate([
            webView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            webView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            webView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            wait.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            wait.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
        wait.startAnimating()
        titleWatch = webView.observe(\.title, options: [.new]) { [weak self] webView, _ in
            DispatchQueue.main.async { self?.title = webView.title }
        }
        webView.load(request)
    }

    @objc private func close() {
        dismiss(animated: true)
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        // The web view holds on to its message handler: let go of it, or the sheet would stay in memory.
        if isBeingDismissed || navigationController?.isBeingDismissed == true {
            webView.configuration.userContentController.removeScriptMessageHandler(forName: "print")
        }
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        if message.name == "print", message.frameInfo.isMainFrame, presentedViewController == nil { share() }
    }

    // MARK: - Links

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
        guard let url = navigationAction.request.url, navigationAction.targetFrame?.isMainFrame != false else {
            decisionHandler(.allow)
            return
        }
        if PageLinks.isFirstPage(url) {
            decisionHandler(.cancel)
            let screen = self.screen
            dismiss(animated: true) { screen?.openFirstPage(query: url.query) }
        } else if screen?.isOwnPage(url) == true || url.scheme == "about" {
            decisionHandler(.allow)
        } else {
            decisionHandler(.cancel)
            UIApplication.shared.open(url)
        }
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse,
                 decisionHandler: @escaping @MainActor (WKNavigationResponsePolicy) -> Void) {
        if navigationResponse.isForMainFrame {
            isPDF = navigationResponse.response.mimeType == "application/pdf"
        }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        guard let url = navigationAction.request.url else { return nil }
        let samePage = url.path == webView.url?.path && url.host == webView.url?.host
        if screen?.isOwnPage(url) == true, !samePage {
            webView.load(navigationAction.request)
        } else {
            UIApplication.shared.open(url)
        }
        return nil
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        wait.stopAnimating()
        shareButton.isEnabled = true
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        failed(error)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        failed(error)
    }

    private func failed(_ error: Error) {
        guard !PageLinks.wasOnlyLeft(error) else { return }
        wait.stopAnimating()
        say(error.localizedDescription) { [weak self] in self?.close() }
    }

    private func say(_ text: String, then: (() -> Void)? = nil) {
        let alert = UIAlertController(title: nil, message: text, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in then?() })
        present(alert, animated: true)
    }

    // MARK: - Share

    @objc private func share() {
        guard let url = webView.url else { return }
        if url.path.hasPrefix("/b/") {
            // A business's public page: its address.
            offer([url])
        } else if isPDF {
            download(url)
        } else {
            // The address of a receipt can hold a private link, so the document itself is shared.
            offerFile(named: (webView.title ?? "BookCi") + ".pdf", with: printedPage())
        }
    }

    private func offer(_ things: [Any]) {
        let sheet = UIActivityViewController(activityItems: things, applicationActivities: nil)
        sheet.popoverPresentationController?.barButtonItem = shareButton
        present(sheet, animated: true)
    }

    private func offerFile(named name: String, with content: Data) {
        let safeName = name.components(separatedBy: CharacterSet(charactersIn: "/\\:")).joined(separator: "-")
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let file = folder.appendingPathComponent(safeName)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try content.write(to: file, options: .completeFileProtection)
            offer([file])
        } catch {
            say(error.localizedDescription)
        }
    }

    private func download(_ url: URL) {
        shareButton.isEnabled = false
        let agent = webView.configuration.applicationNameForUserAgent
        webView.configuration.websiteDataStore.httpCookieStore.getAllCookies { [weak self] cookies in
            var request = URLRequest(url: url)
            let host = url.host ?? ""
            let own = cookies.filter { host == $0.domain || host.hasSuffix($0.domain.hasPrefix(".") ? $0.domain : "." + $0.domain) }
            request.allHTTPHeaderFields = HTTPCookie.requestHeaderFields(with: own)
            if let agent = agent { request.setValue(agent, forHTTPHeaderField: "User-Agent") }
            URLSession.shared.dataTask(with: request) { data, response, error in
                DispatchQueue.main.async {
                    guard let self = self else { return }
                    self.shareButton.isEnabled = true
                    if let data = data, (response as? HTTPURLResponse)?.statusCode == 200, response?.mimeType == "application/pdf" {
                        self.offerFile(named: response?.suggestedFilename ?? "BookCi.pdf", with: data)
                    } else {
                        self.say(error?.localizedDescription ?? "The document could not be loaded. Please try again.")
                    }
                }
            }.resume()
        }
    }

    /// The page as it would be printed, on A4.
    private func printedPage() -> Data {
        let renderer = UIPrintPageRenderer()
        renderer.addPrintFormatter(webView.viewPrintFormatter(), startingAtPageAt: 0)
        let paper = CGRect(x: 0, y: 0, width: 595.2, height: 841.8)
        renderer.setValue(NSValue(cgRect: paper), forKey: "paperRect")
        renderer.setValue(NSValue(cgRect: paper.insetBy(dx: 28, dy: 28)), forKey: "printableRect")
        let content = NSMutableData()
        UIGraphicsBeginPDFContextToData(content, paper, nil)
        renderer.prepare(forDrawingPages: NSRange(location: 0, length: renderer.numberOfPages))
        for page in 0..<renderer.numberOfPages {
            UIGraphicsBeginPDFPage()
            renderer.drawPage(at: page, in: UIGraphicsGetPDFContextBounds())
        }
        UIGraphicsEndPDFContext()
        return content as Data
    }
}
