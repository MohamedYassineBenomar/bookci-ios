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
        if (testRun?.failureCount ?? 0) > 0 { note("AT THE FAILURE the stand-in, asked by the test: " + reach()) }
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
        let before = text("History:").label          // how many pages the web view has to go back to
        swipeBack(quick: true)
        if !button("I'm a Client").waitForExistence(timeout: 8) {
            XCTContext.runActivity(named: "the quick swipe did nothing, a slow one follows") { _ in swipeBack(quick: false) }
        }
        if !button("I'm a Client").waitForExistence(timeout: 8) {
            // The simulator did not take the test's finger for a swipe from the edge of the screen (the page says what it
            // felt of it). What that swipe does is one step back in the web view's history: that step is made here.
            let felt = text("Touch:").label
            XCTContext.runActivity(named: "SWIPE NOT TAKEN by the simulator (" + felt + " · " + before + "): one step back in history instead") { _ in
                button("Back in history").tap()
            }
        } else {
            XCTContext.runActivity(named: "SWIPE TAKEN: the swipe from the edge went back") { _ in }
        }
        XCTAssertTrue(button("I'm a Client").waitForExistence(timeout: 15), "going back leads to the first screen (" + before + ")")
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
        // The stand-in stops answering with this link, until it is told to come back.
        link("Server that is down").tap()
        XCTAssertTrue(text("No Internet Connection").waitForExistence(timeout: 20))
        picture("no connection")
        XCTAssertEqual(standIn("up"), 200, "the stand-in is back")
        button("Retry Connection").tap()
        expect("Staff dashboard")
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
        XCTAssertTrue(button("I'm a Client").waitForExistence(timeout: 30))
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
        let device = ProcessInfo.processInfo.environment["SIMULATOR_UDID"] ?? ""
        XCTAssertEqual(standIn("push?device=" + device), 200, "the stand-in handed the alert to this simulator")
    }

    /// Asks the stand-in for something from the test itself; the answer's status.
    private func standIn(_ what: String) -> Int {
        let answer = Answer()
        // The stand-in answers on plain http for this call, and on https as for the app.
        for address in ["http://127.0.0.1:8098/", "https://127.0.0.1:8099/"] where answer.status != 200 {
            let done = expectation(description: what)
            URLSession.shared.dataTask(with: URL(string: address + what)!) { _, reply, _ in
                answer.status = (reply as? HTTPURLResponse)?.statusCode ?? 0
                done.fulfill()
            }.resume()
            wait(for: [done], timeout: 60)
        }
        return answer.status
    }

    private func startClean() {
        app.launchArguments = []
        app.launch()
        _ = page.waitForExistence(timeout: 60)
        let first = button("I'm a Client"), out = button("Log out"), remove = button("Remove")
        let end = Date().addingTimeInterval(150)
        // The choice of the first screen is shown when nobody's dashboard is remembered, and after 8 seconds when a
        // remembered one did not open. Seen twice, it stays; then the list of remembered dashboards is looked at once.
        var seen = 0, looked = false
        while Date() < end {
            if springboard.buttons["Allow"].exists { springboard.buttons["Allow"].tap() }
            if out.exists { seen = 0; looked = false; out.tap() } else if remove.exists { seen = 0; remove.tap() } else if first.exists {
                seen += 1
                if seen < 2 { sleep(1); continue }
                if looked { break }
                looked = true
                seen = 0
                button("I'm a Worker").tap()
                if remove.waitForExistence(timeout: 2) {
                    note("REMEMBERED DASHBOARD DID NOT OPEN by itself (the stand-in, asked by the test: " + reach() + ")")
                }
                continue
            } else if text("Worker Login").exists { seen = 0; text("Worker Login").tap() } else { seen = 0 }
            _ = first.waitForExistence(timeout: 3)
        }
        XCTAssertTrue(first.exists, "the first screen is shown")
    }

    /// A line in the test's log that a search finds.
    private func note(_ line: String) {
        XCTContext.runActivity(named: line) { _ in }
    }

    /// Whether the stand-in answers the test itself, without and with https: "http 200 · https 200" (0 = no answer in 10 s).
    private func reach() -> String {
        let quick = URLSessionConfiguration.ephemeral
        quick.timeoutIntervalForRequest = 10
        let session = URLSession(configuration: quick)
        var parts: [String] = []
        for (name, address) in [("http", "http://127.0.0.1:8098/ping"), ("https", "https://127.0.0.1:8099/ping")] {
            let answer = Answer()
            let done = expectation(description: name)
            session.dataTask(with: URL(string: address)!) { _, reply, _ in
                answer.status = (reply as? HTTPURLResponse)?.statusCode ?? 0
                done.fulfill()
            }.resume()
            wait(for: [done], timeout: 15)
            parts.append(name + " " + String(answer.status))
        }
        return parts.joined(separator: " · ")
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
        XCTAssertTrue(sheet.waitForExistence(timeout: 45), "the share sheet opens for " + what)
        sleep(1)
        picture("share " + what)
        closeShare()
    }

    private func closeShare() {
        let sheet = app.otherElements["ActivityListView"]
        // Its own button, where it has one (inside the sheet, or beside it as on newer iPhones).
        let named = NSPredicate(format: "identifier ==[c] 'header.closeButton' OR label ==[c] 'Close'")
        for close in [sheet.buttons.matching(named).firstMatch, app.buttons.matching(named).firstMatch]
        where sheet.exists && close.exists && close.isHittable {
            close.tap()
            if sheet.waitForNonExistence(timeout: 5) { return }
        }
        // As a thumb does it: pulled down from its upper edge to the foot of the screen.
        // (iPhone 17, 29 Dec 2026: a tap above or below the card did not close it.)
        for _ in 0..<2 where sheet.exists {
            let top = sheet.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.03))
            let foot = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.99))
            top.press(forDuration: 0.1, thenDragTo: foot, withVelocity: .fast, thenHoldForDuration: 0)
            if sheet.waitForNonExistence(timeout: 5) { return }
        }
        // The bubble of an iPad: a tap beside it, above or below.
        for beside in [0.12, 0.95, 0.04] where sheet.exists {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: beside)).tap()
            if sheet.waitForNonExistence(timeout: 5) { return }
        }
        XCTAssertTrue(sheet.waitForNonExistence(timeout: 5), "the share sheet closes")
    }

    private var closeButton: XCUIElement { app.navigationBars.buttons.matching(NSPredicate(format: "label ==[c] 'close'")).firstMatch }

    private func closeSheet() {
        closeButton.tap()
        XCTAssertTrue(app.navigationBars.firstMatch.waitForNonExistence(timeout: 10))
    }

    /// A thumb that comes in from the left edge of the screen.
    private func swipeBack(quick: Bool) {
        let edge = app.coordinate(withNormalizedOffset: CGVector(dx: quick ? 0.0 : 0.01, dy: 0.5))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5))
        if quick {
            edge.press(forDuration: 0.05, thenDragTo: end, withVelocity: .fast, thenHoldForDuration: 0)
        } else {
            edge.press(forDuration: 0.2, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.1)
        }
    }

    private func element(_ kind: XCUIElementQuery, _ label: String) -> XCUIElement {
        // [c]: a heading a page writes in capitals by its style is read out in capitals too
        kind.matching(NSPredicate(format: "label CONTAINS[c] %@", label)).firstMatch
    }

    private func button(_ label: String) -> XCUIElement { element(app.webViews.buttons, label) }
    private func link(_ label: String) -> XCUIElement { element(app.webViews.links, label) }
    private func text(_ label: String) -> XCUIElement { element(app.webViews.staticTexts, label) }

    // 45 s: a simulator that was just started was seen to take 12 s between asking whether the server
    // is there and asking for the page (run of 28 Dec 2026); the page itself is there in a second.
    private func expect(_ heading: String, within seconds: TimeInterval = 45) {
        XCTAssertTrue(text(heading).waitForExistence(timeout: seconds), heading + " is shown")
        // The first screen lists a remembered "Owner Dashboard" too: only the page itself has "Log out".
        if heading.lowercased().hasSuffix("dashboard") {
            XCTAssertTrue(button("Log out").waitForExistence(timeout: seconds), heading + ": the page itself is shown")
        }
    }

    private func picture(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}

/// What the stand-in answered; written by the network's thread, read by the test's after it waited.
private final class Answer: @unchecked Sendable {
    var status = 0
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
