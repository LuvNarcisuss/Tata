import StoreKitTest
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
        if app.buttons["Continue"].exists, let expected = ProcessInfo.processInfo.environment["TATA_QA_EMAIL"], !app.staticTexts[expected].exists {
            app.buttons["Sign in with another account"].tap()
            XCTAssertTrue(app.textFields["Email"].waitForExistence(timeout: 8))
        }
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
        if !returning {
            let later = app.buttons.matching(NSPredicate(format: "label IN %@", ["以后","Not Now","稍后"])).firstMatch
            if later.waitForExistence(timeout: 2) { later.tap() }
        }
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
    func testConversationSwipeActions() throws {
        let environment = ProcessInfo.processInfo.environment
        guard let older = environment["TATA_QA_OLDER_THREAD"], let newer = environment["TATA_QA_NEWER_THREAD"] else {
            throw XCTSkip("Provide two local QA conversations in chronological order.")
        }
        continueAfterFailure = false
        let app = XCUIApplication()
        func openInbox() throws {
            try enterGallery(app)
            app.buttons["Inbox"].tap()
        }
        let row = app.buttons["inbox.thread." + older]
        let other = app.buttons["inbox.thread." + newer]
        func swipe(_ title: String) {
            XCTAssertTrue(row.waitForExistence(timeout: 15))
            row.swipeLeft()
            let action = app.buttons[title].firstMatch
            XCTAssertTrue(action.waitForExistence(timeout: 5))
            action.tap()
        }
        try openInbox()
        XCTAssertTrue(row.waitForExistence(timeout: 20))
        XCTAssertTrue(other.exists)
        XCTAssertLessThan(other.frame.minY, row.frame.minY)
        row.swipeLeft()
        for label in ["Pin", "Mark as unread", "Delete"] {
            XCTAssertTrue(app.buttons[label].firstMatch.isHittable)
        }
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Conversation swipe actions"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        app.buttons["Pin"].firstMatch.tap()
        XCTAssertLessThan(row.frame.minY, other.frame.minY)
        swipe("Mark as unread")
        app.terminate()
        try openInbox()
        XCTAssertTrue(row.waitForExistence(timeout: 20))
        XCTAssertLessThan(row.frame.minY, other.frame.minY)
        swipe("Mark as read")
        swipe("Mark as unread")
        row.tap()
        XCTAssertTrue(app.buttons["Back"].waitForExistence(timeout: 10))
        app.buttons["Back"].tap()
        row.swipeLeft()
        XCTAssertTrue(app.buttons["Mark as unread"].firstMatch.isHittable)
        app.buttons["Unpin"].firstMatch.tap()
        XCTAssertLessThan(other.frame.minY, row.frame.minY)
        swipe("Delete")
        XCTAssertFalse(row.exists)
        app.terminate()
        try openInbox()
        XCTAssertTrue(other.waitForExistence(timeout: 20))
        XCTAssertFalse(row.exists)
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
        XCTAssertTrue(app.buttons["Chat actions"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Send message"].exists)
        app.buttons["Back"].tap()
        app.buttons["Back"].tap()

        XCTAssertFalse(app.staticTexts["PINNED"].exists)
        let circle = app.buttons["Sketch circle"]
        XCTAssertFalse(circle.exists)
        app.buttons["New message"].tap()
        circle.tap()
        XCTAssertTrue(app.buttons["Chat actions"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Send message"].exists)
        app.buttons["Back"].tap()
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
        XCTAssertTrue(app.buttons["Chat actions"].waitForExistence(timeout: 10))
    }

    @MainActor
    func testChatPhotoAndCallActions() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.resetAuthorizationStatus(for: .camera)
        try enterGallery(app)
        let inbox = app.buttons["Inbox"]
        XCTAssertTrue(inbox.waitForExistence(timeout: 15))
        inbox.tap()
        app.buttons["New message"].tap()
        let contact = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Rowan Hart")).firstMatch
        XCTAssertTrue(contact.waitForExistence(timeout: 20))
        contact.tap()

        let actions = app.buttons["Chat actions"]
        let send = app.buttons["Send message"]
        XCTAssertTrue(actions.waitForExistence(timeout: 10))
        XCTAssertFalse(send.isEnabled)
        func openActions() {
            actions.tap()
            for name in ["Photo", "Voice preview", "Video preview"] {
                XCTAssertTrue(app.buttons[name].isHittable)
            }
        }
        func capture(_ name: String) {
            let screenshot = XCTAttachment(screenshot: app.screenshot())
            screenshot.name = name
            screenshot.lifetime = .keepAlways
            add(screenshot)
        }
        for mode in ["Voice preview", "Video preview"] {
            openActions()
            if mode == "Voice preview" { capture("Chat actions") }
            app.buttons[mode].tap()
            let end = app.buttons["Close preview"]
            XCTAssertTrue(end.waitForExistence(timeout: 8))
            XCTAssertTrue(app.staticTexts["Only on this iPhone"].exists)
            let microphone = app.buttons["Enable microphone"]
            let camera = app.buttons["Turn camera on"]
            let flip = app.buttons["Switch camera"]
            XCTAssertTrue(microphone.exists)
            capture(mode)
            if mode == "Video preview" {
                XCTAssertTrue(flip.exists)
                XCTAssertFalse(flip.isEnabled)
                XCTAssertTrue(camera.isEnabled && camera.isHittable)
                XCTAssertEqual(end.frame.midX, app.frame.midX, accuracy: 1)
                XCTAssertGreaterThanOrEqual(camera.frame.width, 44)
                XCTAssertGreaterThanOrEqual(camera.frame.height, 44)
                XCTAssertLessThan(camera.frame.width, microphone.frame.width)
                XCTAssertLessThanOrEqual(camera.frame.minX - microphone.frame.maxX, 8)
                let speaker = app.buttons["Turn speaker on"]
                XCTAssertEqual(flip.frame.width, camera.frame.width, accuracy: 1)
                XCTAssertEqual(end.frame.midX - flip.frame.midX, camera.frame.midX - end.frame.midX, accuracy: 1)
                XCTAssertEqual(end.frame.midX - speaker.frame.midX, microphone.frame.midX - end.frame.midX, accuracy: 1)
                let controls = [flip, speaker, end, microphone, camera]
                for (left, right) in zip(controls, controls.dropFirst()) {
                    XCTAssertLessThanOrEqual(left.frame.maxX, right.frame.minX)
                    XCTAssertEqual(left.frame.midY, right.frame.midY, accuracy: 1)
                }
                camera.tap()
                let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
                let permission = system.alerts.containing(.staticText, identifier: "Preview your camera on this iPhone.").firstMatch
                XCTAssertTrue(permission.waitForExistence(timeout: 8))
                let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
                screenshot.name = "Camera permission"
                screenshot.lifetime = .keepAlways
                add(screenshot)
                // The system camera prompt orders its actions as Deny, Allow in the device language.
                XCTAssertEqual(permission.buttons.count, 2)
                permission.buttons.element(boundBy: 1).tap()
                if app.buttons["Turn camera off"].waitForExistence(timeout: 3) {
                    XCTAssertTrue(flip.exists)
                    XCTAssertEqual(flip.frame.midY, microphone.frame.midY, accuracy: 1)
                    XCTAssertEqual(end.frame.midX, app.frame.midX, accuracy: 1)
                    app.buttons["Turn camera off"].tap()
                } else {
                    let unavailable = app.alerts.containing(.staticText, identifier: "No camera is available on this device.").firstMatch
                    XCTAssertTrue(unavailable.waitForExistence(timeout: 5))
                    unavailable.buttons["OK"].tap()
                }
                XCTAssertTrue(camera.isHittable)
                XCTAssertTrue(flip.exists)
                XCTAssertFalse(flip.isEnabled)
            } else {
                XCTAssertFalse(camera.exists)
                XCTAssertFalse(flip.exists)
            }
            end.tap()
            XCTAssertTrue(actions.waitForExistence(timeout: 8))
            XCTAssertFalse(send.isEnabled)
        }

        openActions()
        app.buttons["Photo"].tap()
        let firstPhoto = app.images.matching(identifier: "PXGGridLayout-Info").firstMatch
        XCTAssertTrue(firstPhoto.waitForExistence(timeout: 10), "The QA photo library needs a selectable image.")
        // PhotosUI exposes the thumbnail frame through a remote accessibility view.
        let frame = firstPhoto.frame
        XCTAssertTrue(app.frame.contains(CGPoint(x: frame.midX, y: frame.midY)))
        app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: frame.midX - app.frame.minX, dy: frame.midY - app.frame.minY)).tap()
        let remove = app.buttons["Remove attachment"]
        XCTAssertTrue(remove.waitForExistence(timeout: 20))
        XCTAssertTrue(send.isEnabled)
        capture("Photo ready to send")
        let composer = app.descendants(matching: .any).matching(identifier: "chat.composer").firstMatch
        let draft = "Blue pencil " + UUID().uuidString.prefix(4)
        composer.tap()
        composer.typeText(draft)
        app.buttons["Back"].tap()
        app.buttons["Sketch circle"].tap()
        XCTAssertTrue(composer.waitForExistence(timeout: 8))
        XCTAssertNotEqual(composer.value as? String, draft)
        app.buttons["Back"].tap()
        contact.tap()
        XCTAssertTrue(remove.waitForExistence(timeout: 10))
        XCTAssertEqual(composer.value as? String, draft)
        remove.tap()
        XCTAssertTrue(send.isEnabled)
        composer.tap()
        composer.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: draft.count))
        XCTAssertFalse(send.isEnabled)
    }

    @MainActor
    func testInlineDraftsOpenTheSelectedDrawing() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        try enterGallery(app)
        app.buttons["Profile"].tap()
        let drafts = app.buttons["Drafts"]
        XCTAssertTrue(drafts.waitForExistence(timeout: 8))
        drafts.tap()
        XCTAssertTrue(drafts.isSelected)
        XCTAssertTrue(app.buttons["Settings"].exists)
        XCTAssertFalse(app.buttons["Back"].exists)

        app.buttons["New canvas"].tap()
        XCTAssertTrue(app.staticTexts["Start a drawing"].waitForExistence(timeout: 5))
        app.buttons["Back"].tap()
        XCTAssertTrue(drafts.waitForExistence(timeout: 5))
        XCTAssertTrue(drafts.isSelected)

        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "draft.")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 8))
        if !row.isHittable { app.swipeUp() }
        let id = String(row.identifier.dropFirst("draft.".count))
        let capture = XCTAttachment(screenshot: app.screenshot())
        capture.name = "Drafts in Profile"
        capture.lifetime = .keepAlways
        add(capture)
        row.tap()
        XCTAssertTrue(app.staticTexts["studio.drawing." + id].waitForExistence(timeout: 5))
        app.buttons["Profile"].tap()
        XCTAssertTrue(drafts.waitForExistence(timeout: 5))
        XCTAssertTrue(drafts.isSelected)
        app.buttons["Saved"].tap()
        XCTAssertTrue(app.buttons["Saved"].isSelected)
        XCTAssertFalse(app.buttons["New canvas"].exists)
    }

    @MainActor
    func testWithdrawOpenReport() throws {
        guard let subject = ProcessInfo.processInfo.environment["TATA_QA_WITHDRAW_SUBJECT"] else {
            throw XCTSkip("Provide a temporary open work report owned by the QA account.")
        }
        continueAfterFailure = false
        let app = XCUIApplication()
        func openReportHistory() throws {
            try enterGallery(app)
            app.buttons["Profile"].tap()
            app.buttons["Settings"].tap()
            app.buttons["Reported content"].tap()
        }
        try openReportHistory()

        let withdraw = app.buttons["report.withdraw.work/" + subject]
        XCTAssertTrue(withdraw.waitForExistence(timeout: 15))
        withdraw.tap()
        let confirmation = app.alerts["Withdraw this report?"]
        confirmation.buttons["Cancel"].tap()
        XCTAssertTrue(withdraw.exists)
        withdraw.tap()
        confirmation.buttons["Withdraw"].tap()
        XCTAssertTrue(withdraw.waitForNonExistence(timeout: 20))
        XCTAssertFalse(app.alerts.firstMatch.exists)
        app.terminate()
        try openReportHistory()
        let empty = app.staticTexts["No reports yet."]
        let otherReports = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", " · ")).firstMatch
        let loaded = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            empty.exists || otherReports.exists
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [loaded], timeout: 15), .completed)
        XCTAssertFalse(withdraw.exists)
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
    func testFilmPagesExtendBehindStatusBar() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        try enterGallery(app)
        app.buttons["Films"].tap()
        let pager = app.scrollViews["films.pager"].firstMatch
        XCTAssertTrue(pager.waitForExistence(timeout: 10))

        func capture(_ stage: String, playable: Bool = true) throws -> String {
            if playable {
                let pause = app.buttons["Pause"].firstMatch
                XCTAssertTrue(pause.waitForExistence(timeout: 35))
                pause.tap()
                let slider = app.sliders["Film progress"].firstMatch
                XCTAssertTrue(slider.exists)
                slider.adjust(toNormalizedSliderPosition: 0)
            }
            let title = try XCTUnwrap(app.staticTexts.matching(identifier: "film.title")
                .allElementsBoundByIndex.first(where: \.isHittable)).label
            XCTAssertEqual(pager.frame.minY, app.frame.minY, accuracy: 1)
            let search = try XCTUnwrap(app.buttons.matching(identifier: "Search films")
                .allElementsBoundByIndex.first(where: \.isHittable))
            let status = app.statusBars.firstMatch
            XCTAssertGreaterThanOrEqual(search.frame.minY, status.exists ? status.frame.maxY : 20)
            let photo = XCTAttachment(screenshot: app.screenshot())
            photo.name = stage + " - " + title
            photo.lifetime = .keepAlways
            add(photo)
            return title
        }

        let first = try capture("First")
        pager.swipeUp()
        let second = try capture("Forward")
        XCTAssertNotEqual(second, first)
        pager.swipeDown()
        XCTAssertEqual(try capture("Back"), first)

        app.buttons["Search films"].firstMatch.tap()
        let field = app.textFields["Search films or artists"]
        field.tap()
        field.typeText("Cobalt coast")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Cobalt coast")).firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Poster only"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertEqual(try capture("Poster", playable: false), "Cobalt coast")
    }

    @MainActor
    func testArtistProfilesMatchPublishedCatalogAndRelationships() throws {
        struct Expected: Decodable {
            let name, filmTitle: String
            let followers, following: Int
            let cards: [String]
        }
        guard let input = ProcessInfo.processInfo.environment["TATA_QA_ARTIST_PROFILES"] else {
            throw XCTSkip("Provide the current catalog and relationship counts for the artists under review.")
        }
        let profiles = try JSONDecoder().decode([Expected].self, from: Data(input.utf8))
        XCTAssertFalse(profiles.isEmpty)
        continueAfterFailure = false
        let app = XCUIApplication()
        try enterGallery(app)
        app.buttons["Films"].tap()

        for artist in profiles {
            let search = app.buttons["Search films"].firstMatch
            XCTAssertTrue(search.waitForExistence(timeout: 10))
            search.tap()
            let field = app.textFields["Search films or artists"]
            field.tap()
            field.typeText(artist.filmTitle)
            let result = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", artist.filmTitle)).firstMatch
            XCTAssertTrue(result.waitForExistence(timeout: 15))
            result.tap()
            let byline = app.buttons["View " + artist.name + "'s profile"]
            XCTAssertTrue(byline.waitForExistence(timeout: 15))
            byline.tap()
            let count = app.staticTexts["profile.workCount"]
            XCTAssertTrue(count.waitForExistence(timeout: 10))
            XCTAssertEqual(count.label, "\(artist.cards.count) works")
            XCTAssertEqual(app.buttons["connections.Followers"].label, "\(artist.followers) followers")
            XCTAssertEqual(app.buttons["connections.Following"].label, "\(artist.following) following")
            let capture = XCTAttachment(screenshot: app.screenshot())
            capture.name = artist.name + " portfolio"
            capture.lifetime = .keepAlways
            add(capture)

            let tiles = app.scrollViews.buttons.matching(NSPredicate(
                format: "identifier BEGINSWITH %@ OR identifier BEGINSWITH %@", "artwork.", "profile.film."))
            var seen = Set<String>()
            for _ in 0..<4 {
                seen.formUnion(tiles.allElementsBoundByIndex.filter(\.isHittable).map(\.identifier))
                if seen == Set(artist.cards) { break }
                app.scrollViews.firstMatch.swipeUp()
            }
            XCTAssertEqual(seen, Set(artist.cards), artist.name)
            app.buttons["Back"].tap()
        }
    }

    @MainActor
    func testSharedArtworkAndFilmInteractions() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        try enterGallery(app)

        func checkActions(likes: [String], saves: [String], comments: String, name: String) throws {
            for labels in [likes, saves, [comments]] {
                let query = app.buttons.matching(NSPredicate(format: "label IN %@", labels))
                let loaded = NSPredicate { _, _ in
                    query.allElementsBoundByIndex.contains {
                        $0.isHittable && (Int($0.value as? String ?? "") ?? 0) > 0
                    }
                }
                XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: loaded, object: nil)], timeout: 25), .completed)
            }
            let image = XCTAttachment(screenshot: app.screenshot())
            image.name = name
            image.lifetime = .keepAlways
            add(image)
            let post = app.buttons["Post comment"]
            let action = try XCTUnwrap(app.buttons.matching(identifier: comments).allElementsBoundByIndex.first(where: \.isHittable))
            action.tap()
            XCTAssertTrue(post.waitForExistence(timeout: 8))
            if comments == "Artwork comments" {
                XCTAssertTrue(app.staticTexts["artwork.comments.heading"].isHittable)
                XCTAssertFalse(app.sheets.firstMatch.exists)
            }
            XCTAssertFalse(post.isEnabled)
            let field = app.textFields["Add a comment…"]
            field.tap()
            field.typeText("A private test draft")
            XCTAssertTrue(post.isEnabled)
            if comments == "Comments" { app.buttons["Close"].tap() }
            XCTAssertFalse(app.alerts.firstMatch.exists)
        }

        app.buttons["Search works"].tap()
        let workSearch = app.textFields["Search works or artists"]
        XCTAssertTrue(workSearch.waitForExistence(timeout: 12))
        workSearch.tap()
        workSearch.typeText("At the flower stall")
        let work = app.buttons["artwork.published-c5c83f62-34f6-4ab6-9fbc-e35a0ca29a86"]
        XCTAssertTrue(work.waitForExistence(timeout: 25))
        work.tap()
        try checkActions(likes: ["Like artwork", "Unlike artwork"], saves: ["Bookmark artwork", "Unsave artwork"],
                     comments: "Artwork comments", name: "Shared artwork interactions")
        app.buttons["Back"].tap()
        app.buttons["Back"].tap()
        app.buttons["Films"].tap()
        app.buttons["Search films"].firstMatch.tap()
        let filmSearch = app.textFields["Search films or artists"]
        filmSearch.tap()
        filmSearch.typeText("Digging through the record bins")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Digging through the record bins")).firstMatch.tap()
        try checkActions(likes: ["Like film", "Unlike film"], saves: ["Save film", "Remove saved film"],
                     comments: "Comments", name: "Shared film interactions")
    }

    @MainActor
    func testReportArtworkCommentAndFilmReply() throws {
        let env = ProcessInfo.processInfo.environment
        guard let workComment = env["TATA_QA_REPORT_WORK"], let filmReply = env["TATA_QA_REPORT_REPLY"],
              let ownParent = env["TATA_QA_REPORT_PARENT"] else {
            throw XCTSkip("Provide temporary artwork and film comment fixtures for the signed-in QA account.")
        }
        continueAfterFailure = false
        let app = XCUIApplication()
        try enterGallery(app)

        func openWork() {
            app.buttons["Search works"].tap()
            let search = app.textFields["Search works or artists"]
            search.tap()
            search.typeText("Lunch in the long grass")
            let work = app.buttons["artwork.published-04143406-147e-481e-a1e9-da9dc0637c84"]
            XCTAssertTrue(work.waitForExistence(timeout: 20))
            work.tap()
            app.buttons["Artwork comments"].tap()
        }

        func moreButton(_ id: String) -> XCUIElement { app.buttons["comment.more." + id] }
        func reveal(_ button: XCUIElement, in scroll: XCUIElement) {
            for _ in 0..<5 {
                if button.exists && button.isHittable { return }
                scroll.swipeUp()
            }
            XCTAssertTrue(button.isHittable)
        }
        func sendReport(_ id: String, title: String, in scroll: XCUIElement) {
            let button = moreButton(id)
            reveal(button, in: scroll)
            XCTAssertFalse(scroll.buttons.matching(NSPredicate(format: "label IN %@", ["Report", "Report comment", "Report reply"])).firstMatch.exists)
            button.tap()
            let report = app.buttons["Report"]
            XCTAssertTrue(report.waitForExistence(timeout: 5))
            XCTAssertTrue(app.buttons["Block artist"].exists)
            report.tap()
            XCTAssertTrue(app.staticTexts[title].waitForExistence(timeout: 6))
            let send = app.buttons["Send report"]
            XCTAssertFalse(send.isEnabled)
            let reason = app.textFields["Reason"]
            reason.tap()
            reason.typeText("Temporary comment report verification.")
            XCTAssertTrue(send.isEnabled)
            send.tap()
            let receipt = app.alerts["Report submitted"]
            XCTAssertTrue(receipt.waitForExistence(timeout: 15))
            receipt.buttons["OK"].tap()
            XCTAssertTrue(send.waitForNonExistence(timeout: 15))
            XCTAssertFalse(button.exists)
        }

        openWork()
        let article = app.scrollViews["artwork.detail.scroll"]
        sendReport(workComment, title: "Report comment", in: article)
        XCTAssertTrue(app.buttons["Artwork comments"].isHittable)
        app.buttons["Back"].tap()
        app.buttons["Back"].tap()
        app.buttons["Films"].tap()
        app.buttons["Search films"].firstMatch.tap()
        let search = app.textFields["Search films or artists"]
        search.tap()
        let filmTitle = "Digging through the record bins"
        search.typeText(filmTitle)
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", filmTitle)).firstMatch.tap()
        XCTAssertTrue(search.waitForNonExistence(timeout: 10))
        let selectedFilm = app.staticTexts.matching(NSPredicate(format: "identifier == %@ AND label == %@", "film.title", filmTitle)).firstMatch
        let screen = app.frame
        let onScreen = NSPredicate { _, _ in selectedFilm.exists && screen.contains(selectedFilm.frame) }
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: onScreen, object: nil)], timeout: 15), .completed)
        let comments = try XCTUnwrap(app.buttons.matching(identifier: "Comments").allElementsBoundByIndex.first {
            screen.contains($0.frame) && !$0.frame.isEmpty
        })
        comments.tap()
        let filmDiscussion = app.scrollViews["film.comments.list"]
        XCTAssertTrue(filmDiscussion.waitForExistence(timeout: 10))
        sendReport(filmReply, title: "Report reply", in: filmDiscussion)
        XCTAssertTrue(app.staticTexts["Temporary discussion parent."].exists)
        XCTAssertFalse(moreButton(ownParent).exists)
        app.buttons["Close"].firstMatch.tap()
        XCTAssertTrue(comments.isHittable)

        app.buttons["Profile"].tap()
        app.buttons["Settings"].tap()
        app.buttons["Reported content"].tap()
        let byline = "Mira Finch (@mirafinch)"
        for (id, original) in [(workComment, "Temporary artwork discussion check."),
                               (filmReply, "Temporary film reply check.")] {
            let withdraw = app.buttons["report.withdraw.comment/" + id]
            XCTAssertTrue(withdraw.waitForExistence(timeout: 20))
            XCTAssertTrue(withdraw.wait(for: \.isEnabled, toEqual: true, timeout: 45))
            XCTAssertEqual(app.staticTexts["report.author.comment/" + id].label, byline)
            XCTAssertEqual(app.staticTexts["report.text.comment/" + id].label, original)
            XCTAssertFalse(app.staticTexts[id].exists)
            withdraw.tap()
            let confirmation = app.alerts["Withdraw this report?"]
            XCTAssertTrue(confirmation.staticTexts.matching(NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@",
                                                                       byline, original)).firstMatch.exists)
            confirmation.buttons["Withdraw"].tap()
            XCTAssertTrue(withdraw.waitForNonExistence(timeout: 15))
        }
        app.terminate()
        try enterGallery(app)
        openWork()
        reveal(moreButton(workComment), in: article)
    }

    @MainActor
    func testPublicationReportReceiptsAndHistory() throws {
        guard let reason = ProcessInfo.processInfo.environment["TATA_QA_PUBLICATION_REASON"] else {
            throw XCTSkip("Provide a unique reason after checking the QA account has no reports for these publications.")
        }
        continueAfterFailure = false
        let app = XCUIApplication()
        try enterGallery(app)
        let workID = "published-04143406-147e-481e-a1e9-da9dc0637c84"
        let filmID = "02a8ebc6-b9ce-5187-9a6f-c7b9624e6189"
        let workTitle = "Lunch in the long grass"
        let filmTitle = "Digging through the record bins"

        func report(_ kind: String, from menu: XCUIElement) {
            XCTAssertTrue(menu.waitForExistence(timeout: 15))
            menu.tap()
            app.buttons["Report"].tap()
            let form = app.alerts["Report this " + kind + "?"]
            form.textFields["Reason"].tap()
            form.textFields["Reason"].typeText(reason)
            form.buttons["Send report"].tap()
            let receipt = app.alerts["Report submitted"]
            XCTAssertTrue(receipt.waitForExistence(timeout: 20))
            let ok = receipt.buttons["OK"]
            XCTAssertTrue(ok.wait(for: \.isHittable, toEqual: true, timeout: 8))
            let buttonFrame = ok.frame
            XCTAssertTrue(app.frame.contains(buttonFrame))
            app.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: buttonFrame.midX, dy: buttonFrame.midY)).tap()
            XCTAssertTrue(receipt.waitForNonExistence(timeout: 5))
        }

        app.buttons["Search works"].tap()
        let works = app.textFields["Search works or artists"]
        works.tap()
        works.typeText(workTitle)
        app.buttons["artwork." + workID].tap()
        report("work", from: app.buttons["More options"].firstMatch)
        app.buttons["Films"].tap()
        app.buttons["Search films"].firstMatch.tap()
        let films = app.textFields["Search films or artists"]
        films.tap()
        films.typeText(filmTitle)
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", filmTitle)).firstMatch.tap()
        XCTAssertTrue(films.waitForNonExistence(timeout: 10))
        let filmMenu = app.buttons["film.more." + filmID].firstMatch
        XCTAssertTrue(filmMenu.wait(for: \.isHittable, toEqual: true, timeout: 10))
        report("film", from: filmMenu)

        app.buttons["Profile"].tap()
        app.buttons["Settings"].tap()
        app.buttons["Reported content"].tap()
        for (id, title, author) in [("work/" + workID, workTitle, "Iris Bell (@irisbell)"),
                                    ("film/" + filmID, filmTitle, "Ellis Reed (@ellisreed)")] {
            let withdraw = app.buttons["report.withdraw." + id]
            XCTAssertTrue(withdraw.waitForExistence(timeout: 12))
            XCTAssertTrue(withdraw.wait(for: \.isEnabled, toEqual: true, timeout: 45))
            XCTAssertEqual(app.staticTexts["report.title." + id].label, title)
            XCTAssertEqual(app.staticTexts["report.author." + id].label, author)
            let row = app.cells.containing(.button, identifier: "report.withdraw." + id).firstMatch
            XCTAssertTrue(row.staticTexts["Your reason: " + reason].exists)
            withdraw.tap()
            let confirmation = app.alerts["Withdraw this report?"]
            XCTAssertTrue(confirmation.staticTexts.matching(NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", title, author)).firstMatch.exists)
            confirmation.buttons["Cancel"].tap()
            XCTAssertTrue(withdraw.exists)
            withdraw.tap()
            confirmation.buttons["Withdraw"].tap()
            XCTAssertTrue(withdraw.waitForNonExistence(timeout: 15))
        }
    }

    @MainActor
    func testBlockReceiptAndRestore() throws {
        guard ProcessInfo.processInfo.environment["TATA_QA_VERIFY_JUN_BLOCK"] == "1" else {
            throw XCTSkip("Verify that the QA account has no block or follow relationship with Jun Park before running.")
        }
        continueAfterFailure = false
        let app = XCUIApplication()
        try enterGallery(app)
        app.buttons["Search works"].tap()
        let search = app.textFields["Search works or artists"]
        search.tap()
        search.typeText("The long way")
        app.buttons["artwork.the-long-way"].tap()
        app.buttons["More options"].firstMatch.tap()
        app.buttons["Block artist"].tap()
        app.buttons["Block artist"].tap()
        let receipt = app.alerts["Artist blocked"]
        XCTAssertTrue(receipt.waitForExistence(timeout: 45))
        receipt.buttons["OK"].tap()
        XCTAssertTrue(app.buttons["Search works"].isHittable)
        app.buttons["Profile"].tap()
        app.buttons["Settings"].tap()
        app.buttons["Blocked artists"].tap()
        let row = app.cells.containing(.staticText, identifier: "Jun Park").firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 12))
        row.buttons["Unblock"].tap()
        XCTAssertTrue(row.waitForNonExistence(timeout: 20))
    }

    @MainActor
    func testArtworkScrollsIntoItsDiscussion() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        try enterGallery(app)
        app.buttons["Search works"].tap()
        let field = app.textFields["Search works or artists"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText("Lunch in the long grass")
        let result = app.buttons["artwork.published-04143406-147e-481e-a1e9-da9dc0637c84"]
        XCTAssertTrue(result.waitForExistence(timeout: 20))
        result.tap()

        let scroll = app.scrollViews["artwork.detail.scroll"]
        let heading = scroll.staticTexts["artwork.comments.heading"]
        let body = scroll.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "The brim of the hat")).firstMatch
        let reply = scroll.buttons["Reply"].firstMatch
        XCTAssertTrue(scroll.waitForExistence(timeout: 10))
        scroll.swipeUp()
        XCTAssertTrue(body.waitForExistence(timeout: 15))
        XCTAssertTrue(heading.isHittable && body.isHittable && reply.isHittable)
        XCTAssertFalse(app.sheets.firstMatch.exists)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "Artwork inline comments"
        shot.lifetime = .keepAlways
        add(shot)

        scroll.swipeDown()
        app.buttons["Artwork comments"].tap()
        XCTAssertTrue(body.isHittable && reply.isHittable)
        reply.tap()
        let composer = scroll.textFields["Add a comment…"]
        XCTAssertTrue(scroll.staticTexts["Replying to Quinn Lane"].waitForExistence(timeout: 8))
        composer.typeText("I like the light in this photo.")
        XCTAssertTrue(app.buttons["Post comment"].isEnabled)
        scroll.buttons["Cancel"].tap()
        XCTAssertFalse(scroll.staticTexts["Replying to Quinn Lane"].exists)
        XCTAssertFalse(app.sheets.firstMatch.exists)
        app.buttons["Back"].tap()
        XCTAssertTrue(field.waitForExistence(timeout: 8))
    }

    @MainActor
    func testCompactFilmOverlay() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        try enterGallery(app)
        app.buttons["Films"].tap()
        app.buttons["Search films"].firstMatch.tap()
        let search = app.textFields["Search films or artists"]
        search.tap()
        let name = "Halfway across the street"
        search.typeText(name)
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch.tap()
        let title = app.staticTexts.matching(NSPredicate(format: "identifier == %@ AND label == %@", "film.title", name)).firstMatch
        let visibleTitle = NSPredicate { _, _ in title.exists && title.isHittable }
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: visibleTitle, object: nil)], timeout: 15), .completed)
        let pause = app.buttons["Pause"].firstMatch
        XCTAssertTrue(pause.waitForExistence(timeout: 35))
        pause.tap()
        let progress = app.sliders["Film progress"].firstMatch
        progress.adjust(toNormalizedSliderPosition: 0.7)
        let caption = try XCTUnwrap(app.staticTexts.matching(identifier: "film.caption").allElementsBoundByIndex.first(where: \.isHittable))
        let author = app.buttons["View Iris Bell's profile"].firstMatch
        let comments = try XCTUnwrap(app.buttons.matching(identifier: "Comments").allElementsBoundByIndex.first(where: \.isHittable))
        let more = app.buttons["film.more.175f3839-39f8-50e4-bd50-0ce0b61460fd"].firstMatch
        XCTAssertEqual(title.label, name)
        XCTAssertTrue(caption.isHittable && author.isHittable && comments.isHittable && more.isHittable)
        XCTAssertLessThanOrEqual(caption.frame.maxY - author.frame.minY, 150)
        XCTAssertLessThanOrEqual(progress.frame.midY - comments.frame.midY, 260)
        XCTAssertLessThanOrEqual(more.frame.maxY, progress.frame.minY)
        XCTAssertFalse(app.buttons["discussion.excerpt"].exists)
        let layout = XCTAttachment(screenshot: app.screenshot())
        layout.name = "Compact film overlay"
        layout.lifetime = .keepAlways
        add(layout)
        let measurements = XCTAttachment(string: "Author: \(author.frame)\nTitle: \(title.frame)\nCaption: \(caption.frame)\nComments: \(comments.frame)\nMore: \(more.frame)\nProgress: \(progress.frame)")
        measurements.name = "Film overlay frames in points"
        measurements.lifetime = .keepAlways
        add(measurements)
        comments.tap()
        XCTAssertTrue(app.buttons["Post comment"].waitForExistence(timeout: 8))
        let thread = app.scrollViews["film.comments.list"]
        let commentMenu = thread.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "comment.more.")).firstMatch
        XCTAssertTrue(commentMenu.wait(for: \.isHittable, toEqual: true, timeout: 15))
        let commenter = thread.staticTexts["Mira Finch"]
        XCTAssertEqual(commentMenu.frame.midY, commenter.frame.midY, accuracy: 3)
        XCTAssertGreaterThanOrEqual(commentMenu.frame.width, 44)
        XCTAssertGreaterThanOrEqual(commentMenu.frame.height, 44)
        let menuCapture = XCTAttachment(screenshot: app.screenshot())
        menuCapture.name = "Film comment actions"
        menuCapture.lifetime = .keepAlways
        add(menuCapture)
        commentMenu.tap()
        XCTAssertTrue(app.buttons["Block artist"].exists)
        app.buttons["Report"].tap()
        XCTAssertTrue(app.staticTexts["Report comment"].waitForExistence(timeout: 6))
        XCTAssertTrue(app.staticTexts["Mira Finch"].exists)
        app.buttons["Close"].firstMatch.tap()
        XCTAssertTrue(commentMenu.wait(for: \.isHittable, toEqual: true, timeout: 8))
        commentMenu.tap()
        app.buttons["Block artist"].tap()
        XCTAssertTrue(app.staticTexts["Block Mira Finch?"].waitForExistence(timeout: 6))
        app.buttons["Cancel"].tap()
        XCTAssertTrue(commentMenu.isHittable)
        app.buttons["Close"].tap()
        XCTAssertEqual(title.label, name)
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
    func testStudioActionsStayAboveTabBar() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        try enterGallery(app)
        app.buttons["Profile"].tap()
        app.buttons["Drafts"].tap()
        let study = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Poppy study")).firstMatch
        for _ in 0..<8 where !study.isHittable { app.swipeUp() }
        XCTAssertTrue(study.isHittable)
        study.tap()
        XCTAssertTrue(app.staticTexts["Poppy study"].waitForExistence(timeout: 8))

        let save = app.buttons["Save draft"]
        let next = app.buttons["Continue"]
        let tab = app.buttons["Studio"]
        func checkLayout() {
            for action in [save, next] {
                XCTAssertTrue(action.exists)
                XCTAssertLessThanOrEqual(action.frame.maxY + 1, tab.frame.minY,
                    "\(action.label) overlaps the tab bar. Button \(action.frame), tab \(tab.frame).")
                XCTAssertTrue(action.isHittable)
            }
        }
        checkLayout()
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Studio actions above the tab bar"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        save.tap()
        XCTAssertTrue(app.buttons["Draft saved"].waitForExistence(timeout: 5))
        let gap = tab.frame.minY - max(app.buttons["Draft saved"].frame.maxY, next.frame.maxY)
        XCTContext.runActivity(named: "Space below actions: \(gap) pt") { _ in }
        next.tap()
        XCTAssertTrue(app.textFields["Artwork title"].waitForExistence(timeout: 8))
        app.buttons["Back"].tap()
        XCTAssertTrue(tab.waitForExistence(timeout: 5))
        XCTAssertTrue(tab.isSelected)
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
    func testCommunityPlaybackAndWalletPacks() throws {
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
        let catalogSettled = NSPredicate { _, _ in app.buttons["Refresh"].exists || app.alerts.firstMatch.exists }
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: catalogSettled, object: nil)], timeout: 25), .completed)
        if let message = app.alerts.firstMatch.staticTexts.allElementsBoundByIndex.map(\.label).last,
           ["Some packs are unavailable.", "The App Store returned no packs.", "Prices could not be loaded.",
            "The App Store took too long to respond."].contains(where: { message.hasPrefix($0) }) {
            app.alerts.firstMatch.buttons["OK"].tap()
        }
        XCTAssertTrue(app.staticTexts["My Diamonds"].exists)
        for diamonds in [400, 800, 2450, 5150, 10800, 29400, 63700] {
            let row = app.buttons["wallet.package.\(diamonds)"]
            if !row.exists { app.scrollViews.firstMatch.swipeUp() }
            XCTAssertTrue(row.exists)
        }
        XCTAssertTrue(app.buttons["wallet.buy"].exists)

        app.buttons["Back"].tap()
        app.buttons["Studio"].tap()
        app.buttons["Layers"].tap()
        XCTAssertTrue(app.switches["Multiply"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Opacity"].exists)
        app.buttons["Close"].tap()

        app.buttons["Inbox"].tap()
        app.buttons["New message"].tap()
        let circle = app.buttons["Sketch circle"]
        XCTAssertTrue(circle.waitForExistence(timeout: 12))
        circle.tap()
        app.buttons["Members"].tap()
        XCTAssertTrue(app.buttons["Mira Finch"].waitForExistence(timeout: 12))
        XCTAssertFalse(app.alerts.firstMatch.exists)
    }

    @MainActor
    func testWalletOpensAcrossProfileRow() throws {
        continueAfterFailure = false
        let file = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "TataDiamonds", withExtension: "storekit"))
        let storeSession = try SKTestSession(contentsOf: file)
        let app = XCUIApplication()
        try enterGallery(app)
        app.buttons["Profile"].tap()

        withExtendedLifetime(storeSession) {
            let row = app.buttons["Wallet"]
            for offset in [0.02, 0.5, 0.98] {
                XCTAssertTrue(row.waitForExistence(timeout: 8))
                XCTAssertEqual(row.frame.width, app.frame.width, accuracy: 1)
                row.coordinate(withNormalizedOffset: CGVector(dx: offset, dy: 0.5)).tap()
                XCTAssertTrue(app.staticTexts["My Diamonds"].waitForExistence(timeout: 8))
                app.buttons["Back"].tap()
            }
        }
    }

    @MainActor
    func testDiamondPacksSelectAcrossEachRow() throws {
        continueAfterFailure = false
        let file = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "TataDiamonds", withExtension: "storekit"))
        let storeSession = try SKTestSession(contentsOf: file)
        defer { withExtendedLifetime(storeSession) {} }
        let app = XCUIApplication()
        try enterGallery(app)
        app.buttons["Profile"].tap()
        app.buttons["Wallet"].tap()

        let scroll = app.scrollViews.firstMatch
        var previous = app.buttons["wallet.package.400"]
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "selected == true"), object: previous)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 25), .completed)

        func select(_ diamonds: Int, at x: CGFloat = 0.5) {
            let row = app.buttons["wallet.package.\(diamonds)"]
            for _ in 0..<4 where !row.isHittable || row.frame.midY >= scroll.frame.maxY {
                scroll.swipeUp()
            }
            XCTAssertEqual(row.frame.width, app.frame.width, accuracy: 1)
            XCTAssertFalse(row.isSelected)
            row.coordinate(withNormalizedOffset: CGVector(dx: x, dy: 0.5)).tap()
            XCTAssertTrue(row.isSelected)
            XCTAssertFalse(previous.isSelected)
            previous = row
        }

        for diamonds in [800, 400, 2450, 5150, 10800, 29400, 63700] {
            select(diamonds)
        }
        select(29400, at: 0.02)
        select(63700, at: 0.98)
        XCTAssertFalse(app.alerts.firstMatch.exists)
    }

    @MainActor
    func testLocalDiamondPackDelivery() throws {
        continueAfterFailure = false
        #if !targetEnvironment(simulator)
        throw XCTSkip("Run the local StoreKit checkout on the dedicated QA simulator.")
        #endif
        try XCTSkipUnless(ProcessInfo.processInfo.environment["TATA_QA_LOCAL_WALLET"] == "1",
                          "Enable the isolated Xcode wallet test.")
        XCTAssertTrue(Bundle(for: Self.self).bundleIdentifier?.contains(".walletqa.") == true,
                      "Use a dedicated wallet test installation.")
        XCTAssertNotNil(Bundle(for: Self.self).url(forResource: "TataDiamonds", withExtension: "storekit"))
        let app = XCUIApplication()
        let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let buy = app.buttons["wallet.buy"]
        let balance = app.staticTexts["wallet.balance"]

        func openWallet() throws {
            try enterGallery(app)
            app.buttons["Profile"].tap()
            app.buttons["Wallet"].tap()
        }
        func wait(_ condition: NSPredicate, on element: XCUIElement, timeout: TimeInterval = 35, message: String = "") {
            let expectation = XCTNSPredicateExpectation(predicate: condition, object: element)
            XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: timeout), .completed, message)
        }
        try openWallet()
        let enabled = NSPredicate(format: "enabled == true")
        wait(enabled, on: buy, message: "Check that Xcode activated TataDiamonds.storekit for this simulator installation.")
        var expected = try XCTUnwrap(Int(balance.value as? String ?? ""))
        let packs = [(400, "$0.99"), (800, "$1.99"), (2450, "$4.99"), (5150, "$9.99"),
                     (10800, "$19.99"), (29400, "$49.99"), (63700, "$99.99")]

        for (diamonds, price) in packs {
            let row = app.buttons["wallet.package.\(diamonds)"]
            for _ in 0..<6 where !row.isHittable { app.scrollViews.firstMatch.swipeUp() }
            XCTAssertEqual(row.value as? String, price)
            row.tap()
            buy.tap()
            let confirmation = app.alerts["Confirm purchase"]
            XCTAssertTrue(confirmation.staticTexts["Buy \(diamonds.formatted()) Diamonds for \(price)?"].waitForExistence(timeout: 5))
            if diamonds == 400 {
                confirmation.buttons["Cancel"].tap()
                XCTAssertEqual(balance.value as? String, String(expected))
                buy.tap()
            }
            confirmation.buttons["Buy"].tap()
            let sheet = system.otherElements["payment-sheet"]
            XCTAssertTrue(sheet.waitForExistence(timeout: 10))
            if diamonds == 400 {
                sheet.buttons["dismiss"].tap()
                wait(enabled, on: buy)
                XCTAssertEqual(balance.value as? String, String(expected))
                buy.tap()
                confirmation.buttons["Buy"].tap()
                XCTAssertTrue(sheet.waitForExistence(timeout: 10))
            }
            let purchase = sheet.buttons.matching(NSPredicate(format: "identifier IN %@ OR label IN %@",
                ["purchase", "confirm", "buy"], ["Buy", "购买", "購買", "Purchase"])).firstMatch
            XCTAssertTrue(purchase.waitForExistence(timeout: 5))
            purchase.tap()
            let ok = NSPredicate(format: "label IN %@", ["OK", "好", "确定"])
            let systemOK = system.alerts.buttons.matching(ok).firstMatch
            let appOK = app.alerts.buttons.matching(ok).firstMatch
            let success = NSPredicate { _, _ in systemOK.exists || appOK.exists }
            let confirmationSeen = XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: success, object: nil)], timeout: 8)
            if diamonds == 400 {
                XCTAssertEqual(confirmationSeen, .completed)
                let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
                screenshot.name = "Xcode purchase before interrupted delivery"
                screenshot.lifetime = .keepAlways
                add(screenshot)
                app.terminate()
                if systemOK.exists { systemOK.tap() }
                app.launch()
                if appOK.exists { appOK.tap() }
                try openWallet()
            } else if confirmationSeen == .completed {
                if systemOK.exists { systemOK.tap() } else { appOK.tap() }
            }
            expected += diamonds
            for _ in 0..<6 where !balance.isHittable { app.scrollViews.firstMatch.swipeDown() }
            wait(NSPredicate(format: "value == %@", String(expected)), on: balance)
        }
        app.terminate()
        try openWallet()
        wait(NSPredicate(format: "value == %@", String(expected)), on: balance)
        let activity = app.buttons["Recent activity"]
        for _ in 0..<6 where !activity.isHittable { app.scrollViews.firstMatch.swipeUp() }
        activity.tap()
        XCTAssertTrue(app.staticTexts["+\(63700.formatted())"].firstMatch.waitForExistence(timeout: 6))
    }
}

extension CommunityJourneyTests {
    @MainActor
    func testUnsentCircleDraftSurvivesBack() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        try enterGallery(app)
        app.buttons["Inbox"].tap()
        app.buttons["New message"].tap()
        let circle = app.buttons["Sketch circle"]
        circle.tap()
        let field = app.descendants(matching: .any).matching(identifier: "chat.composer").firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        let marker = "QA " + UUID().uuidString.prefix(8)
        field.typeText(marker)
        let composed = try XCTUnwrap(field.value as? String)
        XCTAssertTrue(composed.contains(marker))
        XCTAssertTrue(app.buttons["Send message"].isEnabled)
        app.buttons["Back"].tap()
        circle.tap()
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        XCTAssertEqual(field.value as? String, composed, "Leaving the thread discarded an unsent draft.")
    }

    @MainActor
    func testErasingOnlyVisibleMarkDisablesPublication() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        try enterGallery(app)
        app.buttons["Studio"].tap()
        app.buttons["New canvas"].tap()
        app.buttons["Square"].tap()
        app.buttons["White"].tap()
        app.buttons["Create canvas"].tap()
        let next = app.buttons["Continue"]
        XCTAssertFalse(next.isEnabled)
        app.buttons["Brush library"].tap()
        app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "Ink pen")).firstMatch.tap()
        XCTAssertTrue(app.sliders["Brush size"].exists)
        app.buttons["Apply brush"].tap()
        app.buttons["Choose drawing color"].tap()
        app.buttons["Rose"].tap()
        app.buttons["Use color"].tap()
        let canvas = app.descendants(matching: .any)["Drawing canvas"].firstMatch
        let point = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        func pixels() throws -> Data {
            let image = try XCTUnwrap(canvas.screenshot().image.cgImage)
            let crop = CGRect(x: image.width / 4, y: image.height / 4, width: image.width / 2, height: image.height / 2)
            return try XCTUnwrap(image.cropping(to: crop)?.dataProvider?.data as Data?)
        }
        let blank = try pixels()
        point.tap()
        let painted = try pixels()
        XCTAssertNotEqual(painted, blank)
        app.buttons["Undo"].tap()
        XCTAssertEqual(try pixels(), blank)
        app.buttons["Redo"].tap()
        XCTAssertEqual(try pixels(), painted)
        app.buttons["Layers"].tap()
        app.switches["Multiply"].tap()
        let hide = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Hide ")).firstMatch
        hide.tap()
        app.buttons["Close"].tap()
        XCTAssertFalse(next.isEnabled)
        app.buttons["Layer hidden"].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Show ")).firstMatch.tap()
        app.buttons["Close"].tap()
        app.buttons["Eraser"].tap()
        point.tap()
        XCTAssertEqual(try pixels(), blank, "The drawing should be visually empty.")
        XCTAssertFalse(next.isEnabled, "A fully erased canvas must disable Continue.")
    }

    @MainActor
    func testSavedChipCenterFromPublishedPortfolio() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        try enterGallery(app)
        app.buttons["Profile"].tap()
        let saved = app.buttons["Saved"]
        XCTAssertTrue(saved.waitForExistence(timeout: 8))
        let point = saved.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let before = XCTAttachment(screenshot: app.screenshot())
        before.name = "Profile before tapping Saved"
        before.lifetime = .keepAlways
        add(before)
        point.tap()
        let after = XCTAttachment(screenshot: app.screenshot())
        after.name = "Profile after tapping Saved"
        after.lifetime = .keepAlways
        add(after)
        XCTAssertTrue(saved.exists && saved.isSelected)
        XCTAssertFalse(app.staticTexts["Your artwork"].exists)
    }
}

extension CommunityJourneyTests {
    @MainActor
    func testTemplateGalleryAndDraftRecovery() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        try enterGallery(app)
        app.buttons["Studio"].tap()
        app.buttons["New canvas"].tap()
        app.buttons["studio.chooseTemplate"].tap()
        for (id, price) in [("orchard-pear", "Free"), ("harbor-sail", "Free"),
                            ("tulip-pitcher", "80 Diamonds"), ("glasshouse", "160 Diamonds")] {
            let card = app.buttons["template." + id]
            XCTAssertTrue(card.exists)
            XCTAssertTrue(card.value as? String == price || card.value as? String == "Unlocked")
        }
        let gallery = XCTAttachment(screenshot: app.screenshot())
        gallery.name = "Drawing template gallery"
        gallery.lifetime = .keepAlways
        add(gallery)
        app.buttons["template.orchard-pear"].tap()
        app.buttons["Landscape"].tap()
        app.buttons["Create canvas"].tap()
        let title = app.staticTexts.matching(NSPredicate(format: "label == %@ AND identifier BEGINSWITH %@",
                                                        "Orchard pear", "studio.drawing.")).firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 6))
        let drawingID = title.identifier
        let canvas = app.descendants(matching: .any)["Drawing canvas"].firstMatch
        canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.25)).press(forDuration: 0.1,
            thenDragTo: canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.25)))
        app.buttons["Save draft"].tap()
        XCTAssertTrue(app.buttons["Draft saved"].exists)
        let pixels = try XCTUnwrap(canvas.screenshot().image.pngData())
        app.terminate()
        try enterGallery(app)
        app.buttons["Studio"].tap()
        XCTAssertTrue(app.staticTexts[drawingID].exists)
        XCTAssertTrue(app.staticTexts["4:3"].exists)
        XCTAssertEqual(try XCTUnwrap(canvas.screenshot().image.pngData()), pixels)
        app.buttons["Layers"].tap()
        for name in ["My marks", "Pear contours", "Color study"] {
            XCTAssertTrue(app.buttons["Hide " + name].exists)
        }
        app.buttons["Close"].tap()
    }

    @MainActor
    func testIsolatedTemplateSpending() throws {
        continueAfterFailure = false
        try XCTSkipUnless(Bundle(for: Self.self).bundleIdentifier?.contains(".walletqa.templates.") == true,
                          "Use a fresh, isolated template QA installation.")
        let app = XCUIApplication()
        try enterGallery(app)
        app.buttons["Studio"].tap()
        if !app.buttons["New canvas"].waitForExistence(timeout: 3) {
            app.terminate()
            try enterGallery(app)
            app.buttons["Studio"].tap()
        }
        func choose(_ id: String) {
            app.buttons["New canvas"].tap()
            app.buttons["studio.chooseTemplate"].tap()
            app.buttons["template." + id].tap()
        }
        choose("tulip-pitcher")
        let shortfall = app.alerts["More Diamonds needed"]
        XCTAssertTrue(shortfall.staticTexts["Tulip pitcher costs 80 Diamonds. Your balance is 0. You need 80 more."].waitForExistence(timeout: 6))
        shortfall.buttons["Open wallet"].tap()
        let balance = app.staticTexts["wallet.balance"]
        XCTAssertEqual(balance.value as? String, "0")
        let buy = app.buttons["wallet.buy"]
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true"), object: buy)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 30), .completed)
        buy.tap()
        app.alerts["Confirm purchase"].buttons["Buy"].tap()
        let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let sheet = system.otherElements["payment-sheet"]
        XCTAssertTrue(sheet.waitForExistence(timeout: 15))
        sheet.buttons.matching(NSPredicate(format: "identifier IN %@ OR label IN %@",
            ["purchase", "confirm", "buy"], ["Buy", "购买", "購買", "Purchase"])).firstMatch.tap()
        let ok = NSPredicate(format: "label IN %@", ["OK", "好", "确定"])
        let systemOK = system.alerts.buttons.matching(ok).firstMatch
        let appOK = app.alerts.buttons.matching(ok).firstMatch
        let receiptVisible = NSPredicate { _, _ in systemOK.exists || appOK.exists }
        _ = XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: receiptVisible, object: nil)], timeout: 8)
        if systemOK.exists { systemOK.tap() } else if appOK.exists { appOK.tap() }
        let credited = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "400"), object: balance)
        XCTAssertEqual(XCTWaiter.wait(for: [credited], timeout: 35), .completed)
        app.buttons["Back"].tap()
        let tulipCard = app.buttons["template.tulip-pitcher"]
        XCTAssertTrue(tulipCard.waitForExistence(timeout: 6))
        tulipCard.tap()
        let tulipOffer = app.alerts["Unlock Tulip pitcher?"]
        XCTAssertTrue(tulipOffer.buttons["Spend 80 Diamonds"].waitForExistence(timeout: 5))
        tulipOffer.buttons["Cancel"].tap()
        XCTAssertTrue(tulipCard.waitForExistence(timeout: 6))
        XCTAssertEqual(tulipCard.value as? String, "80 Diamonds")
        tulipCard.tap()
        tulipOffer.buttons["Spend 80 Diamonds"].tap()
        let selection = app.buttons["studio.chooseTemplate"]
        XCTAssertTrue(selection.waitForExistence(timeout: 6))
        XCTAssertTrue(selection.label.contains("80 Diamonds spent · 320 remaining"))

        // Leave canvas setup before creating a draft and verify the debit already exists.
        app.buttons["Back"].tap()
        app.buttons["Profile"].tap()
        app.buttons["Wallet"].tap()
        let spent = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "320"), object: balance)
        XCTAssertEqual(XCTWaiter.wait(for: [spent], timeout: 15), .completed)
        app.buttons["Back"].tap()
        app.buttons["Studio"].tap()
        choose("tulip-pitcher")
        app.buttons["Create canvas"].tap()
        XCTAssertTrue(app.staticTexts["Tulip pitcher"].waitForExistence(timeout: 6))
        choose("glasshouse")
        app.alerts["Unlock Glasshouse?"].buttons["Spend 160 Diamonds"].tap()
        XCTAssertTrue(selection.waitForExistence(timeout: 6))
        XCTAssertTrue(selection.label.contains("160 Diamonds spent · 160 remaining"))
        app.buttons["Create canvas"].tap()
        XCTAssertTrue(app.staticTexts["Glasshouse"].waitForExistence(timeout: 6))
        app.terminate()
        try enterGallery(app)
        app.buttons["Studio"].tap()
        choose("tulip-pitcher")
        app.buttons["Create canvas"].tap()
        XCTAssertTrue(app.staticTexts["Tulip pitcher"].exists)
        app.buttons["Profile"].tap()
        app.buttons["Wallet"].tap()
        let remaining = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "160"), object: balance)
        XCTAssertEqual(XCTWaiter.wait(for: [remaining], timeout: 20), .completed)
        let history = app.buttons["Recent activity"]
        for _ in 0..<5 where !history.isHittable { app.scrollViews.firstMatch.swipeUp() }
        history.tap()
        for title in ["Tulip pitcher", "Glasshouse", "Diamonds added"] {
            XCTAssertTrue(app.staticTexts[title].exists)
        }
    }
}
