import XCTest

/// Function planner and moi register on synthetic, in-memory fixture data only.
@MainActor
final class FunctionPlannerUITests: XCTestCase {
    override func setUp() async throws {
        try await super.setUp()
        continueAfterFailure = false
        await MainActor.run { XCUIDevice.shared.orientation = .portrait }
    }

    func testPlanAFunctionAndWriteMoiQuickly() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-functions", "--dark"]
        app.launch()
        XCTAssertTrue(app.buttons["Home"].firstMatch.waitForExistence(timeout: 15))
        app.buttons["Home"].firstMatch.tap()
        tap("home.functions", app: app)

        XCTAssertTrue(element("function.Priya's wedding", app: app).waitForExistence(timeout: 5))
        XCTAssertTrue(element("moi.upcoming.Murugan", app: app).exists, "Murugan's function shows under Moi")
        capture("Functions", app: app)

        // A planned function: guests and return gifts live inside it.
        tap("function.Priya's wedding", app: app)
        XCTAssertTrue(element("function.guests", app: app).waitForExistence(timeout: 5))
        XCTAssertTrue(element("function.countdown", app: app).label.hasPrefix("In "), element("function.countdown", app: app).label)
        XCTAssertTrue(element("function.progress.returnGifts", app: app).exists, "Getting ready shows return gifts")
        XCTAssertTrue(element("function.quick.guest", app: app).exists)
        capture("Function-Detail", app: app)
        tap("function.guests", app: app)
        XCTAssertTrue(element("guest.Murugan", app: app).waitForExistence(timeout: 5))
        tap("guest.returnGift.Anitha", app: app)
        XCTAssertTrue(element("guests.returnGifts", app: app).label.contains("1 given of 150"), element("guests.returnGifts", app: app).label)
        capture("Function-Guests", app: app)
        goBack(app)
        tap("function.tasks", app: app)
        XCTAssertTrue(element("functionItems.task.Book nadaswaram", app: app).waitForExistence(timeout: 5))
        goBack(app)
        goBack(app)

        // A hosted function's moi register with fast entry.
        tap("function.Our housewarming", app: app)
        tap("function.moi", app: app)
        XCTAssertTrue(element("moi.function.count", app: app).waitForExistence(timeout: 5))
        XCTAssertEqual(element("moi.function.count", app: app).label, "3 entries · 1 gift")
        XCTAssertTrue(element("moi.insights", app: app).exists, "At a glance shows once there are entries")
        tap("moi.addEntry", app: app)
        let name = app.textFields["moi.entry.name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        // Name → village → relation with Return, which then hides the keyboard for the pad.
        name.tap(); name.typeText("Selvi\n")
        app.typeText("Madurai\n")
        app.typeText("Cousin\n")
        tap("moi.entry.quick.501", app: app)
        XCTAssertEqual(element("moi.entry.amount", app: app).value as? String, "501 INR")
        capture("Moi-QuickEntry", app: app)
        tap("moi.entry.saveNext", app: app)
        XCTAssertTrue(element("moi.entry.lastSaved", app: app).waitForExistence(timeout: 5))
        XCTAssertTrue(element("moi.entry.runningTotal", app: app).label.hasPrefix("4 entries"))

        // A second entry straight away, typed on the big number pad.
        name.tap(); name.typeText("Kumar\n")
        app.typeText("\n")
        app.typeText("\n")
        for key in ["2", "5", "1"] { tap("moi.key.\(key)", app: app) }
        tap("moi.entry.saveNext", app: app)
        let running = element("moi.entry.runningTotal", app: app)
        XCTAssertTrue(running.label.hasPrefix("5 entries"), running.label)
        XCTAssertTrue(running.label.contains("2,455"), running.label)

        // Someone already in this register is flagged, and a wrong save can be taken back.
        name.tap(); name.typeText("Murug")
        tap("moi.entry.suggestion.Murugan", app: app)
        XCTAssertTrue(element("moi.entry.duplicate", app: app).waitForExistence(timeout: 5))
        capture("Moi-Repeat", app: app)
        tap("moi.key.1", app: app)
        tap("moi.entry.saveNext", app: app)
        XCTAssertTrue(running.label.hasPrefix("6 entries"), running.label)
        tap("moi.entry.undo", app: app)
        XCTAssertTrue(running.label.hasPrefix("5 entries"), running.label)
        tap("moi.entry.done", app: app)

        XCTAssertTrue(reveal("moi.entry.Selvi", app: app))
        XCTAssertTrue(reveal("moi.entry.Kumar", app: app))
        capture("Moi-Register", app: app)
        goBack(app)
        goBack(app)

        tap("moi.people", app: app)
        tap("moi.person.Selvi", app: app)
        let owed = element("moi.person.toGiveBack", app: app)
        XCTAssertTrue(owed.waitForExistence(timeout: 5))
        XCTAssertTrue(owed.label.contains("501"), owed.label)
        capture("Moi-Person", app: app)
    }

    func testDesignAPrivateInvitationAndOpenOne() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-functions", "--ui-testing-received-invitation"]
        app.launch()

        // A friend's invitation opens from the file in their message and saves in one tap.
        XCTAssertTrue(element("received.save", app: app).waitForExistence(timeout: 15))
        XCTAssertTrue(element("invite.card", app: app).exists)
        capture("Invitation-Received", app: app)
        tap("received.save", app: app)
        XCTAssertTrue(element("received.saved", app: app).waitForExistence(timeout: 5))
        // A sealed reply straight from the app; the chat buttons stay for anyone who prefers them.
        XCTAssertTrue(reveal("received.whatsapp", app: app), "The host gave a reply number")
        let name = app.textFields["received.name"]
        XCTAssertTrue(reveal("received.name", app: app))
        name.tap(); name.typeText("Selvi\n")
        tap("received.sendReply", app: app)
        XCTAssertTrue(element("received.replySent", app: app).waitForExistence(timeout: 5))
        capture("Invitation-Reply", app: app)
        app.buttons["Done"].firstMatch.tap()

        app.buttons["Home"].firstMatch.tap()
        tap("home.functions", app: app)
        tap("function.Kumar's housewarming", app: app)
        XCTAssertTrue(reveal("function.receivedInvitation", app: app), "The card stays with the saved function")
        goBack(app)

        // Our own function: design the card and choose what guests may see.
        tap("function.Priya's wedding", app: app)
        tap("function.invitation", app: app)
        XCTAssertTrue(element("invite.card", app: app).waitForExistence(timeout: 5))
        XCTAssertFalse(element("invite.detailsPreview", app: app).exists, "Nothing extra is shown until it is turned on")
        tap("invite.design.thoranam", app: app)
        app.buttons["Modern"].firstMatch.tap()
        XCTAssertTrue(element("invite.design.bold", app: app).waitForExistence(timeout: 5), "Modern designs sit beside traditional ones")
        tap("invite.design.bold", app: app)
        tap("invite.palette.peacock", app: app)
        capture("Invitation-Modern", app: app)
        let more = app.buttons["More options"].firstMatch
        for _ in 0..<6 where !more.isHittable { app.swipeUp(velocity: .slow) }
        more.tap()
        let gifts = app.switches["invite.section.gifts"].firstMatch
        XCTAssertTrue(reveal("invite.section.gifts", app: app))
        gifts.switches.firstMatch.exists ? gifts.switches.firstMatch.tap() : gifts.tap()
        let details = element("invite.detailsPreview", app: app)
        for _ in 0..<8 where !details.exists { app.swipeDown(velocity: .slow) }
        XCTAssertTrue(details.exists, "The gift wish list shows on a details card once turned on")
        XCTAssertTrue(reveal("invite.privacy", app: app))
        capture("Invitation-Designer", app: app)
        app.buttons["Close"].firstMatch.tap()

        // Each guest is invited from the guest list, so sending marks the right person.
        // Most invitations are given in person or by phone; the list records how.
        tap("function.guests", app: app)
        XCTAssertTrue(element("guest.inviteButton.Anitha", app: app).waitForExistence(timeout: 5))
        XCTAssertTrue(element("guests.fromContacts", app: app).exists)
        capture("Guests-Invite", app: app)
        tap("guest.inviteButton.Anitha", app: app)
        let inPerson = app.buttons["In person"].firstMatch
        XCTAssertTrue(inPerson.waitForExistence(timeout: 5))
        inPerson.tap()
        XCTAssertTrue(element("guest.invite.Anitha", app: app).waitForExistence(timeout: 5))
        XCTAssertTrue(element("guest.invite.Anitha", app: app).label.hasPrefix("In person"), element("guest.invite.Anitha", app: app).label)
        tap("guests.filter.toInvite", app: app)
        XCTAssertTrue(element("guests.empty", app: app).waitForExistence(timeout: 5), "Nobody is left to invite")
        goBack(app)

        tap("function.wishes", app: app)
        XCTAssertTrue(element("wish.Silver kuthuvilakku", app: app).waitForExistence(timeout: 5))
    }

    private func element(_ id: String, app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    /// The system back button sits in the navigation bar on most phones and iPads, and in a side
    /// rail on an iPhone Duo; both carry the same identifier.
    private func goBack(_ app: XCUIApplication) {
        let back = app.buttons.matching(identifier: "BackButton").firstMatch
        guard back.waitForExistence(timeout: 3) else { app.navigationBars.buttons.firstMatch.tap(); return }
        // Scrolling can tuck the chrome away; bring it back before tapping.
        var attempts = 0
        while !back.isHittable && attempts < 3 { app.swipeDown(velocity: .slow); attempts += 1 }
        back.tap()
        Thread.sleep(forTimeInterval: 0.6)
    }

    /// Lists load rows as they scroll in; swipes until the row exists.
    private func reveal(_ id: String, app: XCUIApplication) -> Bool {
        let target = element(id, app: app)
        var attempts = 0
        while !target.waitForExistence(timeout: 2) && attempts < 6 {
            app.swipeUp(velocity: .slow)
            attempts += 1
        }
        return target.exists
    }

    /// Scrolls the foreground content until the control is hittable, then taps it.
    private func tap(_ id: String, app: XCUIApplication) {
        let target = element(id, app: app)
        XCTAssertTrue(reveal(id, app: app), "Missing \(id)")
        var attempts = 0
        while !target.isHittable && attempts < 8 {
            app.swipeUp(velocity: .slow)
            attempts += 1
        }
        target.tap()
    }

    private func capture(_ name: String, app: XCUIApplication) {
        Thread.sleep(forTimeInterval: 1)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
