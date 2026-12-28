import XCTest

@MainActor
final class PostFlowTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchEnvironment["LAHLAH_DEMO"] = "1"
        app.launchEnvironment["LAHLAH_RESET"] = "1" // the Keychain keeps the last run's session
        app.launchEnvironment["LAHLAH_VIDEO"] = Bundle(for: Self.self).path(forResource: "starter-tips", ofType: "mp4")
    }

    private func shot(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    private func signIn() {
        app.launch()
        let email = app.textFields["email"]
        XCTAssertTrue(email.waitForExistence(timeout: 20))
        app.buttons["Use a password instead"].tap()
        email.tap()
        email.typeText("sunny@example.com")
        app.secureTextFields["password"].tap()
        app.secureTextFields["password"].typeText("secret-pass")
        app.buttons["submit"].tap()
        // iOS offers to save the password, over the app.
        if app.buttons["Not Now"].waitForExistence(timeout: 8) { app.buttons["Not Now"].tap() }
        XCTAssertTrue(app.buttons["send"].waitForExistence(timeout: 10))
    }

    func testSignInHero() {
        app.launch()
        XCTAssertTrue(app.buttons["A social post"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["A video"].isSelected)
        shot("hero-video")
        app.buttons["A social post"].tap()
        XCTAssertTrue(app.buttons["A social post"].isSelected)
        sleep(3)
        shot("hero-social")
        app.textFields["email"].tap()
        app.textFields["email"].typeText("sunny@example.com")
        sleep(1)
        shot("hero-typing")
        XCTAssertTrue(app.buttons["submit"].isHittable, "the button stays above the keyboard")
        app.buttons["submit"].tap()
        XCTAssertTrue(app.textFields["code"].waitForExistence(timeout: 10))
        sleep(1)
        shot("hero-code")
        XCTAssertTrue(app.textFields["code"].isHittable)
        guard UIDevice.current.userInterfaceIdiom == .pad else { return }
        app.terminate()
        app.launch()
        shot("hero-upright")
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        sleep(4)
        shot("hero-landscape")
        XCTAssertTrue(app.buttons["submit"].isHittable)
    }

    /// Taps the button in the confirmation, not the one behind it with the same name.
    private func confirm(_ name: String) {
        let all = app.buttons.matching(identifier: name)
        for _ in 0..<20 {
            if all.count > 1, let b = all.allElementsBoundByIndex.first(where: { $0.isHittable }) { b.tap(); return }
            usleep(300_000)
        }
        XCTFail("no confirmation for \(name)")
    }

    private func tab(_ name: String) {
        let bar = app.tabBars.buttons[name].firstMatch
        let b = bar.exists ? bar : app.buttons[name].firstMatch
        // The password offer can still be sliding away, and swallows the first tap.
        for _ in 0..<5 where !b.isSelected { b.tap(); usleep(500_000) }
    }

    func testWriteAndPostToThreeChannels() {
        signIn()
        XCTAssertTrue(app.staticTexts["Uploaded"].firstMatch.waitForExistence(timeout: 10) || app.otherElements["uploaded"].exists)
        XCTAssertFalse(app.buttons["send"].isEnabled)
        app.buttons["write"].scrollIntoView(app)
        app.buttons["write"].tap()
        let topic = app.textViews["topic"].exists ? app.textViews["topic"] : app.textFields["topic"]
        XCTAssertTrue(topic.waitForExistence(timeout: 5))
        topic.typeText("Keeping sourdough starter alive on holiday")
        app.buttons["write-now"].tap()
        XCTAssertTrue(app.staticTexts["TikTok caption"].waitForExistence(timeout: 5))
        shot("2-words")
        XCTAssertEqual(app.staticTexts["problem"].label, "Choose who can watch on TikTok")

        let who = app.buttons["tiktok-privacy"].firstMatch
        who.scrollIntoView(app)
        who.tap()
        app.buttons["Everyone"].firstMatch.tap()
        shot("3-tiktok")
        for _ in 0..<8 { app.scrollViews.firstMatch.swipeDown(velocity: .fast) }
        shot("1-post")
        XCTAssertTrue(app.buttons["send"].isEnabled)
        XCTAssertEqual(app.buttons["send"].label, "Post to 3 channels")
        app.buttons["send"].tap()
        XCTAssertTrue(app.staticTexts["Posted"].waitForExistence(timeout: 25))
        shot("4-posted")
        app.buttons["another"].tap()
        XCTAssertTrue(app.buttons["pick"].waitForExistence(timeout: 5) || app.staticTexts["Uploaded"].exists)

        tab("History")
        XCTAssertTrue(app.staticTexts["Three knife cuts every cook needs"].waitForExistence(timeout: 5))
        shot("5-history")
        app.staticTexts["Three knife cuts every cook needs"].tap()
        XCTAssertTrue(app.buttons["Post now instead"].waitForExistence(timeout: 5))
        app.buttons["Delete"].firstMatch.tap()
        confirm("Delete")
        XCTAssertTrue(app.staticTexts["How to feed a sourdough starter"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Three knife cuts every cook needs"].exists)
    }

    func testWriteSocialPostsWithAnImage() {
        signIn()
        app.buttons["Social marketing"].firstMatch.tap()
        XCTAssertEqual(app.staticTexts["problem"].label, "Write your posts first")
        app.buttons["connect-facebook"].scrollIntoView(app)
        app.buttons["connect-facebook"].tap()
        XCTAssertTrue(app.buttons["page-g1"].waitForExistence(timeout: 5))
        shot("s0-page")
        app.buttons["page-g1"].tap()
        XCTAssertTrue(app.switches["toggle-facebook"].waitForExistence(timeout: 5))
        shot("s1-social")
        let brief = app.descendants(matching: .any)["brief"].firstMatch
        brief.tap()
        brief.typeText("Beginners' pottery class from 6 February")
        app.scrollViews.firstMatch.swipeUp(velocity: .slow)
        app.buttons["AI image"].scrollIntoView(app)
        app.buttons["AI image"].tap()
        app.buttons["write-posts"].scrollIntoView(app)
        app.buttons["write-posts"].tap()
        XCTAssertTrue(app.staticTexts["LinkedIn post"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.images["picture"].waitForExistence(timeout: 10))
        shot("s2-posts")
        XCTAssertEqual(app.buttons["send"].label, "Post to 3 channels")
        XCTAssertTrue(app.buttons["send"].isEnabled)
        app.buttons["send"].tap()
        XCTAssertTrue(app.staticTexts["Posted"].waitForExistence(timeout: 25))
        XCTAssertTrue(app.staticTexts["Facebook"].exists && app.staticTexts["LinkedIn"].exists)
        XCTAssertFalse(app.staticTexts["YouTube"].exists)
        shot("s3-posted")
        app.buttons["another"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["brief"].firstMatch.waitForExistence(timeout: 5))
        app.buttons["Video marketing"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Uploaded"].firstMatch.waitForExistence(timeout: 10), "the video made before is still there")
    }

    /// Light on a dark phone until the user says otherwise; the choice outlives signing out.
    func testThemeIsLightUntilChanged() {
        XCUIDevice.shared.appearance = .dark
        defer { XCUIDevice.shared.appearance = .light }
        app.launchArguments = ["-theme", ""] // no saved choice yet
        app.launch()
        XCTAssertTrue(app.textFields["email"].waitForExistence(timeout: 20))
        XCTAssertGreaterThan(brightness(), 0.7, "light on a dark phone")
        shot("t1-default")
        app.terminate()
        app.launchArguments = []
        signIn()
        tab("Account")
        for (name, dark) in [("Dark", true), ("System", true), ("Light", false), ("System", true), ("Dark", true)] {
            let b = app.buttons[name].firstMatch
            b.scrollIntoView(app)
            b.tap()
            sleep(1)
            XCTAssertEqual(brightness() < 0.5, dark, name)
            shot("t2-\(name)")
        }
        app.buttons["Sign out"].firstMatch.scrollIntoView(app)
        app.buttons["Sign out"].firstMatch.tap()
        confirm("Sign out")
        XCTAssertTrue(app.textFields["email"].waitForExistence(timeout: 5))
        XCTAssertLessThan(brightness(), 0.5, "dark is kept after signing out")
        shot("t3-signed-out")
        XCUIDevice.shared.appearance = .light
        sleep(1)
        XCTAssertLessThan(brightness(), 0.5, "dark stays dark on a light phone")
    }

    /// How light the left edge of the screen is, halfway down: background only.
    private func brightness() -> CGFloat {
        let image = XCUIScreen.main.screenshot().image.cgImage!
        var px = [UInt8](repeating: 0, count: 4)
        let c = CGContext(data: &px, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.draw(image.cropping(to: CGRect(x: 4, y: image.height / 2, width: 4, height: 4))!, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return CGFloat(Int(px[0]) + Int(px[1]) + Int(px[2])) / 765
    }

    func testAccountHasLinksAndDeletion() {
        signIn()
        tab("Account")
        XCTAssertTrue(app.buttons["Disconnect"].firstMatch.waitForExistence(timeout: 5))
        shot("6-account")
        app.buttons["Disconnect"].firstMatch.tap()
        confirm("Disconnect")
        XCTAssertTrue(app.buttons["connect-youtube"].waitForExistence(timeout: 5))
        for name in ["Privacy Policy", "Terms"] { XCTAssertTrue(app.descendants(matching: .any)[name].firstMatch.exists, name) }
        app.buttons["delete-account"].scrollIntoView(app)
        app.buttons["delete-account"].tap()
        app.alerts.buttons["Delete account"].tap()
        XCTAssertTrue(app.textFields["email"].waitForExistence(timeout: 5))
    }
}

private extension XCUIElement {
    @MainActor func scrollIntoView(_ app: XCUIApplication) {
        // Something behind the see-through bar at the bottom counts as hittable, but can't be tapped.
        let send = app.buttons["send"]
        for _ in 0..<12 {
            let floor = send.exists ? send.frame.minY - 45 : app.frame.maxY - 110
            if exists, isHittable, frame.maxY < floor { return }
            app.swipeUp(velocity: .slow)
        }
    }
}
