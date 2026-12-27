import XCTest

/// The app against a real LahLah Post server. Skipped unless it's told where:
/// TEST_RUNNER_LAHLAH_SERVER, TEST_RUNNER_LAHLAH_EMAIL and TEST_RUNNER_LAHLAH_PASSWORD.
/// The account needs YouTube and Instagram connected. Saves a draft and deletes it; posts nothing.
@MainActor
final class LiveServerTests: XCTestCase {
    func testDraftRoundTrip() throws {
        continueAfterFailure = false
        let env = ProcessInfo.processInfo.environment
        guard let server = env["LAHLAH_SERVER"], let account = env["LAHLAH_EMAIL"], let password = env["LAHLAH_PASSWORD"] else { throw XCTSkip("No server given") }
        let app = XCUIApplication()
        app.launchEnvironment = ["LAHLAH_SERVER": server, "LAHLAH_RESET": "1", "LAHLAH_VIDEO": Bundle(for: Self.self).path(forResource: "starter-tips", ofType: "mp4")!]
        app.launch()

        XCTAssertTrue(app.textFields["email"].waitForExistence(timeout: 20))
        app.buttons["Use a password instead"].tap()
        app.textFields["email"].tap()
        app.textFields["email"].typeText(account)
        app.secureTextFields["password"].tap()
        app.secureTextFields["password"].typeText("wrong-password")
        app.buttons["submit"].tap()
        XCTAssertTrue(app.staticTexts["error"].waitForExistence(timeout: 20), "a wrong password is explained")
        app.secureTextFields["password"].tap()
        app.secureTextFields["password"].typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 20) + password)
        app.buttons["submit"].tap()
        if app.buttons["Not Now"].waitForExistence(timeout: 8) { app.buttons["Not Now"].tap() }

        XCTAssertTrue(app.staticTexts["Uploaded"].firstMatch.waitForExistence(timeout: 60))
        let title = "Draft from the app \(Int(Date().timeIntervalSince1970))"
        reach(app.textFields["title"], app).tap()
        app.typeText(title)
        reach(app.textFields["caption"], app).tap()
        app.typeText("One caption for both #test")
        reach(app.buttons["Draft"], app).tap()
        XCTAssertEqual(app.buttons["send"].label, "Save draft")
        app.buttons["send"].tap()
        XCTAssertTrue(app.staticTexts["Draft saved"].waitForExistence(timeout: 60))

        let history = app.tabBars.buttons["History"].firstMatch
        (history.exists ? history : app.buttons["History"].firstMatch).tap()
        XCTAssertTrue(app.staticTexts[title].waitForExistence(timeout: 20))
        if env["LAHLAH_KEEP"] != nil { return }
        app.staticTexts[title].tap()
        app.buttons["Delete"].firstMatch.tap()
        let all = app.buttons.matching(identifier: "Delete")
        for _ in 0..<20 where all.count < 2 { usleep(300_000) }
        try XCTUnwrap(all.allElementsBoundByIndex.first { $0.isHittable }).tap()
        XCTAssertTrue(app.navigationBars["History"].waitForExistence(timeout: 20))
        XCTAssertFalse(app.staticTexts[title].exists)
    }

    /// Needs Facebook, LinkedIn and Instagram connected, and a photo in the simulator's library.
    func testSocialDraftWithOwnPhoto() throws {
        continueAfterFailure = false
        let env = ProcessInfo.processInfo.environment
        guard let server = env["LAHLAH_SERVER"], let account = env["LAHLAH_EMAIL"], let password = env["LAHLAH_PASSWORD"] else { throw XCTSkip("No server given") }
        let app = XCUIApplication()
        app.launchEnvironment = ["LAHLAH_SERVER": server, "LAHLAH_RESET": "1"]
        app.launch()
        XCTAssertTrue(app.textFields["email"].waitForExistence(timeout: 20))
        app.buttons["Use a password instead"].tap()
        app.textFields["email"].tap()
        app.textFields["email"].typeText(account)
        app.secureTextFields["password"].tap()
        app.secureTextFields["password"].typeText(password)
        app.buttons["submit"].tap()
        if app.buttons["Not Now"].waitForExistence(timeout: 8) { app.buttons["Not Now"].tap() }

        XCTAssertTrue(app.buttons["Social marketing"].firstMatch.waitForExistence(timeout: 20))
        app.buttons["Social marketing"].firstMatch.tap()
        let brief = app.descendants(matching: .any)["brief"].firstMatch
        brief.tap()
        let topic = "Pottery class \(Int(Date().timeIntervalSince1970))"
        brief.typeText(topic)
        app.scrollViews.firstMatch.swipeUp(velocity: .slow)
        reach(app.buttons["My own"], app).tap()
        reach(app.buttons["pick-image"], app).tap()
        let photo = app.images.matching(NSPredicate(format: "label BEGINSWITH 'Photo'")).firstMatch
        XCTAssertTrue(photo.waitForExistence(timeout: 20))
        photo.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() // the picker says its photos can't be tapped
        XCTAssertTrue(app.images["picture"].waitForExistence(timeout: 30))
        app.swipeUp(velocity: .slow)
        reach(app.buttons["write-posts"], app).tap()
        XCTAssertTrue(app.staticTexts["LinkedIn post"].waitForExistence(timeout: 60))
        reach(app.buttons["Draft"], app).tap()
        XCTAssertEqual(app.buttons["send"].label, "Save draft")
        app.buttons["send"].tap()
        XCTAssertTrue(app.staticTexts["Draft saved"].waitForExistence(timeout: 60))
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); shot.lifetime = .keepAlways; add(shot)
    }

    private func reach(_ e: XCUIElement, _ app: XCUIApplication) -> XCUIElement {
        // Something behind the bar at the bottom counts as hittable, but can't be tapped.
        for _ in 0..<12 where !(e.exists && e.isHittable && e.frame.maxY < app.buttons["send"].frame.minY - 45) { app.swipeUp(velocity: .slow) }
        return e
    }
}
