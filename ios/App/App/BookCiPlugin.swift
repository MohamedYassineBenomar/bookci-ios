import UIKit
import AVFoundation
import Capacitor

/// What the app's first page asks of the phone itself.
@objc(BookCiPlugin)
final class BookCiPlugin: CAPPlugin, CAPBridgedPlugin {
    let identifier = "BookCiPlugin"
    let jsName = "BookCi"
    let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "openSettings", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "scanCode", returnType: CAPPluginReturnPromise)
    ]

    /// BookCi's page in the phone's Settings, where notifications and the camera are switched on.
    @objc func openSettings(_ call: CAPPluginCall) {
        DispatchQueue.main.async {
            guard let url = URL(string: UIApplication.openSettingsURLString) else {
                call.reject("No settings page")
                return
            }
            UIApplication.shared.open(url) { _ in call.resolve() }
        }
    }

    /// Reads one QR code. Answers `{status: "ok", value: "…"}`, or status `closed`, `denied` (no permission for the
    /// camera) or `unavailable` (no camera).
    @objc func scanCode(_ call: CAPPluginCall) {
        let hint = call.getString("hint") ?? ""
        guard AVCaptureDevice.default(for: .video) != nil else {
            call.resolve(["status": "unavailable"])
            return
        }
        AVCaptureDevice.requestAccess(for: .video) { [weak self] allowed in
            DispatchQueue.main.async {
                guard allowed else {
                    call.resolve(["status": "denied"])
                    return
                }
                let scanner = ScannerViewController(hint: hint) { value in
                    if let value = value {
                        call.resolve(["status": "ok", "value": value])
                    } else {
                        call.resolve(["status": "closed"])
                    }
                }
                self?.bridge?.viewController?.present(scanner, animated: true)
            }
        }
    }
}
