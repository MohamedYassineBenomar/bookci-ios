import XCTest

/// Real taps on the simulator, against the stand-in server of tests/stand_in.py.
final class AppTests: XCTestCase {
    private var app: XCUIApplication!
    private var page: XCUIElement { app.webViews.firstMatch }
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        startClean()
    }

    override func tearDown() {
        picture("end of " + name)
        app.terminate()
    }

    // MARK: - Tests

    func test01FirstScreen() {
        XCTAssertTrue(button("I'm a Client").exists)
        XCTAssertTrue(button("I'm a Worker").exists)
        XCTAssertTrue(button("Scan a BookCi code").exists)
        XCTAssertFalse(text("Enable Notifications").exists, "a client is not asked for notifications")
        picture("first screen")
    }

    func test02ClientLoginAndSwipeBack() {
        button("I'm a Client").tap()
        expect("Client login")
        XCTAssertTrue(text("Agent:").label.contains("BookCiApp/iOS"), text("Agent:").label)
        picture("client login")
        swipeBack()
        XCTAssertTrue(button("I'm a Client").waitForExistence(timeout: 15), "the swipe goes back to the first screen")
    }

    func test03WorkerSignsInAndIsRemembered() {
        signIn("https://bookci.app/staff/example-token?lang=en")
        expect("Staff dashboard")
        picture("staff dashboard")

        app.terminate()
        app.launch()
        expect("Staff dashboard")

        button("Log out").tap()
        XCTAssertTrue(text("Saved Dashboards").waitForExistence(timeout: 15), "log out leads to the first screen, not to an error")
        XCTAssertTrue(text("Example Barbershop").waitForExistence(timeout: 15), "the business's own name is shown")
        picture("saved dashboards")
        button("Remove").tap()
        XCTAssertTrue(page.textFields.firstMatch.waitForExistence(timeout: 5))
    }

    func test04WrongInput() {
        button("I'm a Worker").tap()
        button("Open Dashboard").tap()
        XCTAssertTrue(text("Please paste your dashboard link or token").waitForExistence(timeout: 5))
    }

    func test05ReceiptAndQrSheetOpenInsideTheApp() {
        signIn("https://bookci.app/owner/example-owner")
        expect("Owner dashboard")

        link("Receipt").tap()
        XCTAssertTrue(app.navigationBars["Receipt R-2026-000001"].waitForExistence(timeout: 15), "the owner is still known on the sheet")
        picture("receipt on a sheet")
        shareAndClose("a receipt")
        app.webViews.buttons["Print"].tap()
        XCTAssertTrue(app.otherElements["ActivityListView"].waitForExistence(timeout: 20), "the page's own Print button works")
        closeShare()
        closeSheet()

        button("QR sheet").tap()
        XCTAssertTrue(closeButton.waitForExistence(timeout: 15))
        sleep(2)
        picture("qr sheet")
        shareAndClose("bookci-qr-example")
        closeSheet()

        link("Preview my business").tap()
        XCTAssertTrue(app.navigationBars["Example business page"].waitForExistence(timeout: 15))
        closeSheet()
        expect("Owner dashboard")
    }

    func test06LogOutOnASheet() {
        signIn("https://bookci.app/owner/example-owner")
        expect("Owner dashboard")
        link("Receipt").tap()
        XCTAssertTrue(app.navigationBars["Receipt R-2026-000001"].waitForExistence(timeout: 15))
        // The sheet's page lies over the dashboard: its "Log out" is the last one.
        app.webViews.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Log out")).allElementsBoundByIndex.last!.tap()
        XCTAssertTrue(text("Saved Dashboards").waitForExistence(timeout: 15))
    }

    func test07NoServerAndPagesThatWereLeft() {
        signIn("https://bookci.app/staff/example-token")
        expect("Staff dashboard")

        link("Slow page").tap()
        sleep(1)
        button("Log out").tap()
        XCTAssertTrue(text("Saved Dashboards").waitForExistence(timeout: 5), "leaving a slow page is no lost connection")
        XCTAssertFalse(text("No Internet Connection").exists)

        text("Example Barbershop").tap()
        expect("Staff dashboard")
        link("Server that is down").tap()
        XCTAssertTrue(text("No Internet Connection").waitForExistence(timeout: 15))
        picture("no connection")
        // The page tries again by itself and returns to the dashboard.
        expect("Staff dashboard", within: 30)
    }

    func test08ScanWithoutACamera() {
        button("Scan a BookCi code").tap()
        XCTAssertTrue(text("This device has no camera for scanning.").waitForExistence(timeout: 10))
    }

    func test09AlertWhileTheAppIsClosed() {
        signIn("https://bookci.app/staff/example-token")
        allowAlerts()
        XCUIDevice.shared.press(.home)
        sleep(2)
        sendAlert()
        XCTAssertTrue(alert.waitForExistence(timeout: 20), "the alert is shown while the app is closed")
        picture("alert")
        alert.tap()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 15))
        XCTAssertTrue(text("Alert opened: new_booking").waitForExistence(timeout: 15), "the page is told which alert was tapped")
    }

    func test10LanguageOfThePhone() {
        app.terminate()
        app.launchArguments = ["-AppleLanguages", "(es)", "-AppleLocale", "es_ES"]
        app.launch()
        button("I'm a Client").tap()
        expect("Client login")
        XCTAssertTrue(text("Language: es").waitForExistence(timeout: 5), "the pages are told the phone's language")
        XCTAssertTrue(text("Asked for: es").exists, text("Asked for:").label)
    }

    func test11Sideways() {
        signIn("https://bookci.app/staff/example-token")
        expect("Staff dashboard")
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(2)
        picture("sideways")
        XCTAssertTrue(button("Log out").isHittable)
        XCUIDevice.shared.orientation = .portrait
        sleep(1)
    }

    func test12AlertOnALockedScreen() throws {
        signIn("https://bookci.app/staff/example-token")
        allowAlerts()
        let lock = NSSelectorFromString("pressLockButton")
        guard XCUIDevice.shared.responds(to: lock) else { throw XCTSkip("this simulator cannot be locked from a test") }
        XCUIDevice.shared.perform(lock)
        sleep(4)
        picture("locked screen before the alert")
        sendAlert()
        XCTAssertTrue(alert.waitForExistence(timeout: 20), "the alert lights up the locked screen")
        sleep(1)
        picture("alert on a locked screen")
        XCUIDevice.shared.press(.home)
        sleep(1)
        springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.99))
            .press(forDuration: 0.1, thenDragTo: springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)))
        app.activate()
    }

    // MARK: - Help

    /// The alert as the phone shows it, on the home screen or the locked screen.
    private var alert: XCUIElement {
        springboard.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "New booking")).firstMatch
    }

    private func allowAlerts() {
        let allow = springboard.buttons["Allow"]
        if allow.waitForExistence(timeout: 10) {
            picture("permission for alerts")
            allow.tap()
        }
        XCTAssertTrue(text("Alerts: granted").waitForExistence(timeout: 10))
    }

    /// Asks the stand-in to hand the simulator an alert, as Apple's service would.
    private func sendAlert() {
        let done = expectation(description: "push")
        URLSession.shared.dataTask(with: URL(string: "http://127.0.0.1:8099/push")!) { _, _, _ in done.fulfill() }.resume()
        wait(for: [done], timeout: 60)
    }

    private func startClean() {
        app.launchArguments = []
        app.launch()
        _ = page.waitForExistence(timeout: 60)
        let first = button("I'm a Client"), out = button("Log out"), remove = button("Remove")
        let end = Date().addingTimeInterval(90)
        while !first.exists || !first.isHittable, Date() < end {
            if springboard.buttons["Allow"].exists { springboard.buttons["Allow"].tap() }
            if out.exists { out.tap() } else if remove.exists { remove.tap() } else if text("Worker Login").exists { text("Worker Login").tap() }
            _ = first.waitForExistence(timeout: 3)
        }
        XCTAssertTrue(first.exists, "the first screen is shown")
    }

    private func signIn(_ address: String) {
        button("I'm a Worker").tap()
        let field = page.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(address + "\n")
    }

    private func shareAndClose(_ what: String) {
        app.navigationBars.buttons["Share"].tap()
        let sheet = app.otherElements["ActivityListView"]
        XCTAssertTrue(sheet.waitForExistence(timeout: 20), "the share sheet opens for " + what)
        sleep(1)
        picture("share " + what)
        closeShare()
    }

    private func closeShare() {
        let sheet = app.otherElements["ActivityListView"]
        let close = sheet.buttons["Close"].exists ? sheet.buttons["Close"] : sheet.buttons["header.closeButton"]
        if close.exists { close.tap() } else { app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08)).tap() }
        XCTAssertTrue(sheet.waitForNonExistence(timeout: 10))
    }

    private var closeButton: XCUIElement { app.navigationBars.buttons.matching(NSPredicate(format: "label ==[c] 'close'")).firstMatch }

    private func closeSheet() {
        closeButton.tap()
        XCTAssertTrue(app.navigationBars.firstMatch.waitForNonExistence(timeout: 10))
    }

    private func swipeBack() {
        let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 0.0, dy: 0.5))
        edge.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)))
    }

    private func element(_ kind: XCUIElementQuery, _ label: String) -> XCUIElement {
        kind.matching(NSPredicate(format: "label CONTAINS %@", label)).firstMatch
    }

    private func button(_ label: String) -> XCUIElement { element(app.webViews.buttons, label) }
    private func link(_ label: String) -> XCUIElement { element(app.webViews.links, label) }
    private func text(_ label: String) -> XCUIElement { element(app.webViews.staticTexts, label) }

    private func expect(_ heading: String, within seconds: TimeInterval = 20) {
        XCTAssertTrue(text(heading).waitForExistence(timeout: seconds), heading + " is shown")
    }

    private func picture(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}

/// Looks at the real site: the first screen and the public log-in page for clients. Nothing is sent.
final class LiveLook: XCTestCase {
    func testLook() {
        let app = XCUIApplication()
        app.launch()
        let client = app.webViews.buttons.matching(NSPredicate(format: "label CONTAINS %@", "I'm a Client")).firstMatch
        XCTAssertTrue(client.waitForExistence(timeout: 60))
        sleep(1)
        picture("live 1 first screen")
        client.tap()
        XCTAssertTrue(app.webViews.textFields.firstMatch.waitForExistence(timeout: 30))
        sleep(2)
        picture("live 2 client login")
    }

    private func picture(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
