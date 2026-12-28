import UIKit
import AVFoundation

/// The camera, full screen, until a QR code is read or the person closes it.
final class ScannerViewController: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
    private let hint: String
    private var answer: ((String?) -> Void)?
    private let session = AVCaptureSession()
    private let work = DispatchQueue(label: "app.bookci.mobile.scanner")
    private lazy var picture = AVCaptureVideoPreviewLayer(session: session)

    init(hint: String, answer: @escaping (String?) -> Void) {
        self.hint = hint
        self.answer = answer
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .fullScreen
    }

    required init?(coder: NSCoder) { nil }

    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .portrait }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        picture.videoGravity = .resizeAspectFill
        view.layer.addSublayer(picture)
        drawFrame()

        guard let camera = AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: camera), session.canAddInput(input) else { return }
        let codes = AVCaptureMetadataOutput()
        guard session.canAddOutput(codes) else { return }
        session.addInput(input)
        session.addOutput(codes)
        codes.setMetadataObjectsDelegate(self, queue: .main)
        codes.metadataObjectTypes = [.qr]
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        picture.frame = view.bounds
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        work.async { [session] in session.startRunning() }
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        work.async { [session] in session.stopRunning() }
        finish(nil)
    }

    func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput metadataObjects: [AVMetadataObject],
                        from connection: AVCaptureConnection) {
        guard let code = metadataObjects.first as? AVMetadataMachineReadableCodeObject, let value = code.stringValue else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        finish(value)
        dismiss(animated: true)
    }

    /// Answers once only.
    private func finish(_ value: String?) {
        answer?(value)
        answer = nil
    }

    @objc private func close() {
        dismiss(animated: true)
    }

    private func drawFrame() {
        let frame = UIView()
        frame.layer.borderColor = UIColor.white.cgColor
        frame.layer.borderWidth = 3
        frame.layer.cornerRadius = 24
        frame.isUserInteractionEnabled = false

        let text = UILabel()
        text.text = hint
        text.textColor = .white
        text.font = .preferredFont(forTextStyle: .headline)
        text.adjustsFontForContentSizeCategory = true
        text.numberOfLines = 0
        text.textAlignment = .center
        text.layer.shadowOpacity = 0.8
        text.layer.shadowRadius = 4
        text.layer.shadowOffset = .zero

        let button = UIButton(type: .close, primaryAction: UIAction { [weak self] _ in self?.close() })
        button.overrideUserInterfaceStyle = .dark

        for part in [frame, text, button] as [UIView] {
            part.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(part)
        }
        NSLayoutConstraint.activate([
            frame.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            frame.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            frame.widthAnchor.constraint(equalToConstant: 250),
            frame.heightAnchor.constraint(equalToConstant: 250),
            text.topAnchor.constraint(equalTo: frame.bottomAnchor, constant: 24),
            text.leadingAnchor.constraint(equalTo: view.layoutMarginsGuide.leadingAnchor, constant: 16),
            text.trailingAnchor.constraint(equalTo: view.layoutMarginsGuide.trailingAnchor, constant: -16),
            button.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 12),
            button.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -16),
            button.widthAnchor.constraint(equalToConstant: 44),
            button.heightAnchor.constraint(equalToConstant: 44)
        ])
    }
}
