import UIKit
import Capacitor
import FirebaseCore
import FirebaseMessaging
import UserNotifications

@main
class AppDelegate: UIResponder, UIApplicationDelegate {

    /// Booking alerts are sent through Firebase, whose settings are in GoogleService-Info.plist.
    /// The file is not in this repository; without it the app works, only without alerts.
    private var alertsAvailable = false

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        if Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil {
            FirebaseApp.configure()
            Messaging.messaging().delegate = self
            alertsAvailable = true
        }
        return true
    }

    func application(_ application: UIApplication,
                     configurationForConnecting connectingSceneSession: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let config = UISceneConfiguration(name: "Default Configuration", sessionRole: connectingSceneSession.role)
        config.delegateClass = SceneDelegate.self
        return config
    }

    // MARK: - Booking alerts

    /// Apple gives the phone's own token; the BookCi server needs the Firebase one, so that is what the pages get.
    /// The server addresses every phone by its Firebase token, as it does for the Android app. Firebase's newer way
    /// (installation IDs, `register(completion:)`) is off by default and needs the server to change first, so the
    /// two "deprecated" notes of the compiler here are expected.
    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        guard alertsAvailable else {
            alertsFailed(AlertsError.notConfigured)
            return
        }
        Messaging.messaging().apnsToken = deviceToken
        Messaging.messaging().token { [weak self] token, error in
            if let token = token {
                NotificationCenter.default.post(name: .capacitorDidRegisterForRemoteNotifications, object: token)
            } else {
                self?.alertsFailed(error ?? AlertsError.noToken)
            }
        }
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        alertsFailed(error)
    }

    private func alertsFailed(_ error: Error) {
        NotificationCenter.default.post(name: .capacitorDidFailToRegisterForRemoteNotifications, object: error)
    }
}

extension AppDelegate: MessagingDelegate {
    /// Firebase replaces a phone's token from time to time. The page that is open registers the new one at once;
    /// otherwise the next dashboard that is opened does.
    func messaging(_ messaging: Messaging, didReceiveRegistrationToken fcmToken: String?) {
        guard let token = fcmToken else { return }
        DispatchQueue.main.async {
            guard UIApplication.shared.isRegisteredForRemoteNotifications else { return }
            NotificationCenter.default.post(name: .capacitorDidRegisterForRemoteNotifications, object: token)
        }
    }
}

enum AlertsError: LocalizedError {
    case notConfigured
    case noToken

    var errorDescription: String? {
        switch self {
        case .notConfigured: return "Booking alerts are not set up in this build"
        case .noToken: return "No token for booking alerts"
        }
    }
}
