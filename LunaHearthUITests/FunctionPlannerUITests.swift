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
        XCTAssertTrue(app.buttons["More"].firstMatch.waitForExistence(timeout: 15))
        app.buttons["More"].firstMatch.tap()
        tap("more.functions", app: app)

        XCTAssertTrue(element("function.Priya's wedding", app: app).waitForExistence(timeout: 5))
        XCTAssertTrue(element("moi.upcoming.Murugan", app: app).exists, "Murugan's function shows under Moi")
        capture("Functions", app: app)

        // A planned function: guests and return gifts live inside it.
        tap("function.Priya's wedding", app: app)
        XCTAssertTrue(element("function.guests", app: app).waitForExistence(timeout: 5))
        capture("Function-Detail", app: app)
        tap("function.guests", app: app)
        XCTAssertTrue(element("guest.Murugan", app: app).waitForExistence(timeout: 5))
        tap("guest.returnGift.Anitha", app: app)
        XCTAssertTrue(element("guests.returnGifts", app: app).label.contains("1 given of 150"), element("guests.returnGifts", app: app).label)
        capture("Function-Guests", app: app)
        app.navigationBars.buttons.firstMatch.tap()
        tap("function.tasks", app: app)
        XCTAssertTrue(element("functionItems.task.Book nadaswaram", app: app).waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        app.navigationBars.buttons.firstMatch.tap()

        // A hosted function's moi register with fast entry.
        tap("function.Our housewarming", app: app)
        tap("function.moi", app: app)
        XCTAssertTrue(element("moi.function.count", app: app).waitForExistence(timeout: 5))
        XCTAssertEqual(element("moi.function.count", app: app).label, "3 entries · 1 gift")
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
        tap("moi.entry.done", app: app)

        XCTAssertTrue(element("moi.entry.Selvi", app: app).waitForExistence(timeout: 5))
        XCTAssertTrue(element("moi.entry.Kumar", app: app).exists)
        capture("Moi-Register", app: app)
        app.navigationBars.buttons.firstMatch.tap()
        app.navigationBars.buttons.firstMatch.tap()

        tap("moi.people", app: app)
        tap("moi.person.Selvi", app: app)
        let owed = element("moi.person.toGiveBack", app: app)
        XCTAssertTrue(owed.waitForExistence(timeout: 5))
        XCTAssertTrue(owed.label.contains("501"), owed.label)
        capture("Moi-Person", app: app)
    }

    private func element(_ id: String, app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    /// Scrolls the foreground content until the control is hittable, then taps it.
    private func tap(_ id: String, app: XCUIApplication) {
        let target = element(id, app: app)
        XCTAssertTrue(target.waitForExistence(timeout: 5), "Missing \(id)")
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
