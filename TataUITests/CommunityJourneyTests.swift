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
            let excerpt = try XCTUnwrap(app.buttons.matching(identifier: "discussion.excerpt")
                .allElementsBoundByIndex.first(where: \.isHittable))
            let label = excerpt.label
            let separator = try XCTUnwrap(label.range(of: ", "))
            let author = String(label[..<separator.lowerBound])
            let body = String(label[separator.upperBound...])
            XCTAssertFalse(author.isEmpty)
            XCTAssertFalse(body.isEmpty)
            let image = XCTAttachment(screenshot: app.screenshot())
            image.name = name
            image.lifetime = .keepAlways
            add(image)
            excerpt.tap()
            let post = app.buttons["Post comment"]
            XCTAssertTrue(post.waitForExistence(timeout: 8))
            XCTAssertTrue(app.staticTexts[author].firstMatch.exists)
            XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label == %@", body)).firstMatch.exists)
            XCTAssertFalse(post.isEnabled)
            let field = app.textFields["Add a comment…"]
            field.tap()
            field.typeText("A private test draft")
            XCTAssertTrue(post.isEnabled)
            app.buttons["Close"].tap()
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
