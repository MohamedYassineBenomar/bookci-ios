import UIKit
import WebKit

/// Keeps the pages clear of the clock and the camera, and paints that strip in the colour of the page under it.
final class RootViewController: UIViewController {
    let pages = PagesViewController()
    private var pageColour: NSKeyValueObservation?
    private var clockStyle: UIStatusBarStyle = .lightContent

    override var preferredStatusBarStyle: UIStatusBarStyle { clockStyle }

    override func viewDidLoad() {
        super.viewDidLoad()
        paint(UIColor(named: "LaunchBackground") ?? .black)

        addChild(pages)
        pages.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(pages.view)
        NSLayoutConstraint.activate([
            pages.view.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            pages.view.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
            pages.view.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
            pages.view.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        pages.didMove(toParent: self)

        pageColour = pages.webView?.observe(\.underPageBackgroundColor, options: [.new]) { [weak self] webView, _ in
            DispatchQueue.main.async {
                guard let colour = webView.underPageBackgroundColor else { return }
                self?.paint(colour)
            }
        }
    }

    private func paint(_ colour: UIColor) {
        let solid = colour.resolvedColor(with: traitCollection)
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        guard solid.getRed(&red, green: &green, blue: &blue, alpha: &alpha), alpha > 0.9 else { return }
        view.backgroundColor = solid
        clockStyle = (0.299 * red + 0.587 * green + 0.114 * blue) > 0.6 ? .darkContent : .lightContent
        setNeedsStatusBarAppearanceUpdate()
    }
}
