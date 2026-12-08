import XCTest

final class CommunityJourneyTests: XCTestCase {
    @MainActor
    private func agreementLink(_ title: String, in app: XCUIApplication) -> XCUIElement {
        app.links.matching(NSPredicate(format: "label IN %@", [
            title, title.replacingOccurrences(of: " ", with: "\u{00A0}")
        ])).firstMatch
    }

    @MainActor
    func testSignUpGuideOpensPasswordConfirmation() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        app.buttons["Welcome to Tata"].tap()
        if app.buttons["Sign in with another account"].exists {
            app.buttons["Sign in with another account"].tap()
        }

        let guide = app.buttons["account.switchEntryMode"]
        XCTAssertTrue(guide.waitForExistence(timeout: 10))
        XCTAssertTrue(guide.label.contains("Sign up"))
        XCTAssertTrue(guide.isHittable)
        let capture = XCTAttachment(screenshot: app.screenshot())
        capture.name = "Sign in with registration link"
        capture.lifetime = .keepAlways
        add(capture)
        guide.tap()
        XCTAssertTrue(app.staticTexts["Create an account"].exists)
        let create = app.buttons["Create account"]
        create.tap()
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.staticTexts["Please agree to the Terms of Service and Privacy Policy to continue."].waitForExistence(timeout: 5))
        alert.buttons["OK"].tap()
        guide.tap()
        XCTAssertTrue(app.buttons["Sign in"].exists)

        let email = app.textFields["Email"]
        let address = "guide-" + UUID().uuidString.lowercased() + "@mail.tata.invalid"
        email.tap()
        email.typeText(address)
        if !guide.isHittable { app.swipeUp() }
        guide.tap()
        XCTAssertEqual(email.value as? String, address)
        let firstPassword = "StudioPaper42"
        app.secureTextFields["Password"].tap()
        app.secureTextFields["Password"].typeText(firstPassword)
        if !create.isHittable { app.swipeUp() }
        app.buttons["Agree to the Terms of Service and Privacy Policy"].tap()
        create.tap()
        XCTAssertTrue(app.staticTexts["Register with this email and password?"].waitForExistence(timeout: 20))
        app.buttons["OK"].tap()
        let confirmation = app.secureTextFields["Confirm password"]
        XCTAssertTrue(confirmation.waitForExistence(timeout: 5))
        let prefill = try XCTUnwrap(app.secureTextFields["Password"].value as? String)
        XCTAssertEqual(prefill.count, firstPassword.count)
        XCTAssertTrue([nil, "", "Confirm password"].contains(confirmation.value as? String))
        XCTAssertTrue(app.buttons["Confirm"].exists)
    }

    @MainActor
    func testReleaseAgreementsAndLogin() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"]
        let environment = ProcessInfo.processInfo.environment
        let email = try XCTUnwrap(environment["TATA_QA_EMAIL"])
        let password = try XCTUnwrap(environment["TATA_QA_PASSWORD"])
        let consent = app.buttons["Agree to the Terms of Service and Privacy Policy"]

        func checkDocuments(before action: XCUIElement) {
            XCTAssertEqual(consent.value as? String, "Unchecked")
            action.tap()
            let alert = app.alerts.firstMatch
            XCTAssertTrue(alert.staticTexts["Please agree to the Terms of Service and Privacy Policy to continue."].waitForExistence(timeout: 5))
            alert.buttons["OK"].tap()
            let titles = ["Terms of Service", "Privacy Policy"]
            let links = titles.map { agreementLink($0, in: app) }
            for link in links { XCTAssertTrue(link.waitForExistence(timeout: 5)) }
            if app.frame.width >= 393 {
                XCTAssertEqual(links[0].frame.midY, links[1].frame.midY, accuracy: 2)
                XCTAssertLessThan(links[0].frame.maxX, links[1].frame.minX)
            }
            let capture = XCTAttachment(screenshot: app.screenshot())
            capture.name = action.label + " agreement layout"
            capture.lifetime = .keepAlways
            add(capture)
            for (title, link) in zip(titles, links) {
                link.tap()
                XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 5))
                XCTAssertTrue(app.descendants(matching: .any)["agreement.pdf"].firstMatch.waitForExistence(timeout: 5))
                XCTAssertFalse(app.staticTexts["This document is unavailable."].exists)
                app.buttons["Done"].tap()
            }
            XCTAssertEqual(consent.value as? String, "Unchecked")
        }

        app.launch()
        app.buttons["Welcome to Tata"].tap()
        XCTAssertTrue(consent.waitForExistence(timeout: 10))
        if app.buttons["Sign in with another account"].exists {
            app.buttons["Sign in with another account"].tap()
        }
        let address = app.textFields["Email"]
        XCTAssertTrue(address.waitForExistence(timeout: 10))
        address.tap()
        address.typeText(email)
        app.secureTextFields["Password"].tap()
        app.secureTextFields["Password"].typeText(password)
        let signIn = app.buttons["Sign in"]
        if !signIn.isHittable { app.swipeUp() }
        checkDocuments(before: signIn)
        XCTAssertEqual(address.value as? String, email)
        consent.tap()
        signIn.tap()
        XCTAssertTrue(app.buttons["Gallery"].waitForExistence(timeout: 30))

        app.terminate()
        app.launch()
        app.buttons["Welcome to Tata"].tap()
        let resume = app.buttons["Continue"]
        XCTAssertTrue(resume.waitForExistence(timeout: 10))
        checkDocuments(before: resume)
        consent.tap()
        resume.tap()
        XCTAssertTrue(app.buttons["Gallery"].waitForExistence(timeout: 30))
    }

    @MainActor
    func testAgreementLinksWrapAtLargerTextSize() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", UIContentSizeCategory.extraExtraLarge.rawValue]
        app.launch()
        app.buttons["Welcome to Tata"].tap()
        let terms = agreementLink("Terms of Service", in: app)
        let privacy = agreementLink("Privacy Policy", in: app)
        XCTAssertTrue(terms.waitForExistence(timeout: 5))
        XCTAssertTrue(privacy.isHittable)
        XCTAssertGreaterThan(privacy.frame.midY, terms.frame.midY)
        XCTAssertLessThanOrEqual(privacy.frame.maxX, app.frame.maxX)
        let capture = XCTAttachment(screenshot: app.screenshot())
        capture.name = "Larger text agreement layout"
        capture.lifetime = .keepAlways
        add(capture)
    }

    @MainActor
    private func enterGallery(_ app: XCUIApplication) throws {
        app.launch()

        app.buttons["Welcome to Tata"].tap()
        let consent = app.buttons["Agree to the Terms of Service and Privacy Policy"]
        XCTAssertTrue(consent.waitForExistence(timeout: 8))
        let returning = app.buttons["Continue"].exists
        if returning {
            consent.tap()
            app.buttons["Continue"].tap()
        } else {
            let environment = ProcessInfo.processInfo.environment
            let email = try XCTUnwrap(environment["TATA_QA_EMAIL"], "Provide a QA account to the test runner.")
            let password = try XCTUnwrap(environment["TATA_QA_PASSWORD"], "Provide its password to the test runner.")
            app.textFields["Email"].tap()
            app.textFields["Email"].typeText(email)
            app.secureTextFields["Password"].tap()
            app.secureTextFields["Password"].typeText(password)
            if !consent.isHittable { app.swipeUp() }
            consent.tap()
            app.buttons["Sign in"].tap()
        }

        let gallery = app.buttons["Gallery"]
        XCTAssertTrue(gallery.waitForExistence(timeout: 30))
        if !returning, !gallery.isHittable, app.sheets.firstMatch.exists {
            // Resume the session without interacting with the system password-saving sheet.
            app.terminate()
            app.launch()
            app.buttons["Welcome to Tata"].tap()
            consent.tap()
            app.buttons["Continue"].tap()
            XCTAssertTrue(gallery.waitForExistence(timeout: 30))
        }
    }

    @MainActor
    func testDirectMessagesRequireMutualFollows() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        try enterGallery(app)
        let mutual = "Rowan Hart"
        let oneWay = "Ellis Reed"
        func artistRow(_ name: String) -> XCUIElement {
            app.buttons.matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
        }

        app.buttons["Inbox"].tap()
        app.buttons["New message"].tap()
        XCTAssertTrue(artistRow(mutual).waitForExistence(timeout: 20))
        XCTAssertFalse(artistRow(oneWay).exists)
        artistRow(mutual).tap()
        XCTAssertTrue(app.buttons["Attach artwork"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Send message"].exists)
        app.buttons["Back"].tap()
        app.buttons["Back"].tap()

        let circle = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Sketch circle")).firstMatch
        circle.tap()
        XCTAssertTrue(app.buttons["Attach artwork"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Send message"].exists)
        app.buttons["Back"].tap()
        app.buttons["Profile"].tap()
        app.buttons["connections.Following"].tap()
        XCTAssertTrue(artistRow(oneWay).waitForExistence(timeout: 10))
        artistRow(oneWay).tap()
        XCTAssertTrue(app.buttons["Unfollow"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["Message"].exists)
        app.buttons["Back"].tap()
        artistRow(mutual).tap()
        XCTAssertTrue(app.buttons["Message"].waitForExistence(timeout: 10))
        app.buttons["Message"].tap()
        XCTAssertTrue(app.buttons["Attach artwork"].waitForExistence(timeout: 10))
    }

    @MainActor
    func testProfileSettingsAndInlineCollections() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        try enterGallery(app)
        app.buttons["Profile"].tap()
        let settings = app.buttons["Settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 8))
        settings.tap()
        XCTAssertTrue(app.staticTexts["Settings"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Terms of Service"].exists)
        XCTAssertTrue(app.buttons["Privacy Policy"].exists)
        XCTAssertTrue(app.buttons["Sign out"].exists)
        XCTAssertTrue(app.buttons["Delete account"].exists)
        app.buttons["Blocked artists"].tap()
        XCTAssertTrue(app.staticTexts["Blocked artists"].waitForExistence(timeout: 5))
        app.buttons["Close"].firstMatch.tap()
        app.buttons["Close"].firstMatch.tap()

        for collection in ["Saved", "Liked"] {
            let chip = app.buttons[collection]
            if !chip.isHittable { app.swipeUp() }
            chip.tap()
            XCTAssertTrue(chip.isSelected)
            XCTAssertFalse(app.buttons["Back"].exists)
            let card = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "artwork.")).firstMatch
            XCTAssertTrue(card.waitForExistence(timeout: 20))
            if !card.isHittable { app.swipeUp() }
            let title = try XCTUnwrap(card.label.components(separatedBy: ",").first)
            let capture = XCTAttachment(screenshot: app.screenshot())
            capture.name = "Inline " + collection
            capture.lifetime = .keepAlways
            add(capture)
            card.tap()
            XCTAssertTrue(app.staticTexts[title].firstMatch.waitForExistence(timeout: 8))
            app.buttons["Back"].tap()
            XCTAssertTrue(chip.waitForExistence(timeout: 5))
            XCTAssertTrue(chip.isSelected)
            XCTAssertFalse(app.alerts.firstMatch.exists, app.alerts.firstMatch.debugDescription)
        }
        app.buttons["Works"].tap()
        XCTAssertTrue(app.buttons["Works"].isSelected)
    }

    @MainActor
    func testCommunityDiscoveryAndPortfolio() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        try enterGallery(app)
        app.buttons["Search works"].tap()
        let search = app.textFields["Search works or artists"]
        search.tap()
        search.typeText("@almareed")
        let portrait = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "Red Collar")).firstMatch
        XCTAssertTrue(portrait.waitForExistence(timeout: 5))
        portrait.tap()
        XCTAssertTrue(app.staticTexts["Red Collar"].waitForExistence(timeout: 5))
        app.buttons["Back"].tap()
        app.buttons["Back"].tap()

        app.buttons["Profile"].tap()
        app.buttons["connections.Following"].tap()
        let artist = app.scrollViews.buttons.firstMatch
        XCTAssertTrue(artist.waitForExistence(timeout: 15))
        artist.tap()
        XCTAssertTrue(app.staticTexts["Artist profile"].waitForExistence(timeout: 5))
        app.buttons["Back"].tap()
        app.buttons["Back"].tap()
        let movie = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "profile.film.")).firstMatch
        if !movie.isHittable { app.swipeUp() }
        XCTAssertTrue(movie.waitForExistence(timeout: 10))
        let selectedTitle = try XCTUnwrap(movie.label.components(separatedBy: ",").first)
        movie.tap()
        XCTAssertTrue(app.staticTexts[selectedTitle].firstMatch.waitForExistence(timeout: 8))
        XCTAssertTrue(app.sliders["Film progress"].firstMatch.waitForExistence(timeout: 30))
    }

    @MainActor
    func testStudioDraftRecoveryAndLayerRendering() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        try enterGallery(app)
        app.buttons["Studio"].tap()
        app.buttons["New canvas"].tap()
        app.buttons["Landscape"].tap()
        app.buttons["Gray"].tap()
        app.buttons["Create canvas"].tap()
        XCTAssertTrue(app.staticTexts["4:3"].waitForExistence(timeout: 5))

        app.terminate()
        try enterGallery(app)
        app.buttons["Studio"].tap()
        XCTAssertTrue(app.staticTexts["4:3"].exists)
        let canvas = app.descendants(matching: .any)["Drawing canvas"].firstMatch
        func pixels() throws -> Data {
            let image = try XCTUnwrap(canvas.screenshot().image.cgImage)
            let crop = CGRect(x: image.width / 4, y: image.height / 4,
                              width: image.width / 2, height: image.height / 2)
            return try XCTUnwrap(image.cropping(to: crop)?.dataProvider?.data as Data?)
        }
        let paper = try pixels()
        canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).press(forDuration: 0.1,
            thenDragTo: canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.5)))
        let painted = try pixels()
        XCTAssertNotEqual(paper, painted, "The brush must leave a visible mark.")
        app.buttons["Layers"].tap()
        app.sliders["Layer opacity"].adjust(toNormalizedSliderPosition: 0)
        app.buttons["Close"].tap()
        XCTAssertEqual(try pixels(), paper, "A transparent layer must reveal the paper in the live canvas.")
        app.buttons["Undo"].tap()
        XCTAssertEqual(try pixels(), painted)
        app.buttons["Layers"].tap()
        app.buttons["Add layer"].tap()
        let down = app.buttons["Move down"]
        if !down.isHittable { app.scrollViews.firstMatch.swipeUp() }
        down.tap()
        XCTAssertFalse(down.isEnabled)
        app.buttons["Close"].tap()
        app.buttons["Eraser"].tap()
        app.buttons["Save draft"].tap()
        app.terminate()
        try enterGallery(app)
        app.buttons["Studio"].tap()
        XCTAssertEqual(app.buttons["Eraser"].value as? String, "Selected")
        XCTAssertEqual(try pixels(), painted)
        app.buttons["Layers"].tap()
        XCTAssertTrue(app.buttons["Move up"].isEnabled)
        XCTAssertFalse(app.buttons["Move down"].isEnabled)
        app.buttons["Close"].tap()
    }

    @MainActor
    func testCommunityPlaybackAndUnconfiguredWallet() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        try enterGallery(app)
        let films = app.buttons["Films"]
        XCTAssertTrue(films.waitForExistence(timeout: 30))
        films.tap()
        let timeline = app.sliders["Film progress"].firstMatch
        XCTAssertTrue(timeline.waitForExistence(timeout: 45), "A shared film should load from Storage.")
        let original = timeline.value as? String
        let advances = NSPredicate { _, _ in (timeline.value as? String) != original }
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: advances, object: nil)], timeout: 12), .completed)

        let notices = app.alerts.firstMatch
        XCTAssertFalse(notices.exists, notices.exists ? notices.staticTexts.allElementsBoundByIndex.map(\.label).joined(separator: " ") : "")
        app.buttons["Profile"].tap()
        app.buttons["Wallet"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["My wallet"].waitForExistence(timeout: 5))
        for tier in 1...7 {
            let pack = app.staticTexts["Pack \(tier)"]
            if !pack.exists { app.swipeUp() }
            XCTAssertTrue(pack.exists)
        }
        XCTAssertTrue(app.staticTexts["Purchases are currently unavailable."].exists)

        app.buttons["Back"].tap()
        app.buttons["Studio"].tap()
        app.buttons["Layers"].tap()
        XCTAssertTrue(app.switches["Multiply"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Opacity"].exists)
        app.buttons["Close"].tap()

        app.buttons["Inbox"].tap()
        let circle = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "Sketch circle")).firstMatch
        XCTAssertTrue(circle.waitForExistence(timeout: 12))
        circle.tap()
        app.buttons["Members"].tap()
        XCTAssertTrue(app.buttons["Mira Finch"].waitForExistence(timeout: 12))
        XCTAssertFalse(app.alerts.firstMatch.exists)
    }
}
