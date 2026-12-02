import XCTest

/// Moi notebook flow on synthetic, in-memory fixture data only.
@MainActor
final class MoiNotebookUITests: XCTestCase {
    override func setUp() async throws {
        try await super.setUp()
        continueAfterFailure = false
        await MainActor.run { XCUIDevice.shared.orientation = .portrait }
    }

    func testFastEntryUpdatesFunctionTotalsAndPeopleLedger() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--ui-testing-moi", "--dark"]
        app.launch()
        XCTAssertTrue(app.buttons["Home"].firstMatch.waitForExistence(timeout: 15))
        app.buttons["Home"].firstMatch.tap()
        tap("home.moi", app: app)

        XCTAssertTrue(element("moi.function.Our housewarming", app: app).waitForExistence(timeout: 5))
        XCTAssertTrue(element("moi.upcoming.Murugan", app: app).exists, "Murugan's upcoming function shows in Coming up")
        capture("Moi-Notebook", app: app)

        tap("moi.function.Our housewarming", app: app)
        XCTAssertTrue(element("moi.function.count", app: app).waitForExistence(timeout: 5))
        XCTAssertEqual(element("moi.function.count", app: app).label, "3 entries · 1 gift")
        capture("Moi-Function", app: app)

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
