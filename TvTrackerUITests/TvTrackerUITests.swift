import XCTest

/// End-to-end flows against the offline sample catalog, so the tests never touch the network.
final class TvTrackerUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testAddingFirstShowFromEmptyState() throws {
        let app = launch(seeded: false)

        XCTAssertTrue(app.staticTexts["No Shows Yet"].waitForExistence(timeout: 5))
        app.buttons["findShowsButton"].tap()

        let searchField = app.searchFields.firstMatch
        XCTAssertTrue(searchField.waitForExistence(timeout: 5))
        searchField.tap()
        searchField.typeText("Northern")

        let addButton = app.buttons["add-1001"]
        XCTAssertTrue(addButton.waitForExistence(timeout: 5))
        addButton.tap()
        XCTAssertTrue(app.buttons["add-1001"].waitForNonExistence(timeout: 5), "Added shows lose their add button")

        // Dismiss the keyboard, which covers the tab bar while searching.
        searchField.typeText("\n")
        app.tabBars.buttons["Watching"].tap()
        XCTAssertTrue(row(app, "Northern Lights").waitForExistence(timeout: 5))
        // Episode details load right after adding; the show then moves under "Today".
        XCTAssertTrue(
            app.staticTexts["Today"].waitForExistence(timeout: 5), "The show airs today in the sample catalog")
    }

    @MainActor
    func testWatchingListIsGroupedByReleaseDay() throws {
        let app = launch(seeded: true)

        XCTAssertTrue(row(app, "Northern Lights").waitForExistence(timeout: 5))
        let today = app.staticTexts["Today"].frame.minY
        let tomorrow = app.staticTexts["Tomorrow"].frame.minY
        XCTAssertLessThan(today, row(app, "Northern Lights").frame.minY)
        XCTAssertLessThan(row(app, "Northern Lights").frame.minY, tomorrow)
        XCTAssertGreaterThan(row(app, "Signal Fire").frame.minY, tomorrow)

        let unscheduled = app.staticTexts["No Upcoming Episodes"]
        scroll(app, toReveal: unscheduled)
        XCTAssertTrue(app.staticTexts["Later"].exists)
        XCTAssertGreaterThan(row(app, "Glass Orchard").frame.minY, unscheduled.frame.minY)
    }

    @MainActor
    func testSwipingMarksAShowWatched() throws {
        let app = launch(seeded: true)

        let signalFire = row(app, "Signal Fire")
        XCTAssertTrue(signalFire.waitForExistence(timeout: 5))
        signalFire.swipeRight()
        app.collectionViews.buttons["Watched"].tap()
        XCTAssertTrue(signalFire.waitForNonExistence(timeout: 5))

        app.tabBars.buttons["Watched"].tap()
        XCTAssertTrue(row(app, "Signal Fire").waitForExistence(timeout: 5))
        XCTAssertTrue(row(app, "Lantern Street").exists, "Seeded watched show is listed")
    }

    @MainActor
    func testDetailChangesStatusAndPlatform() throws {
        let app = launch(seeded: true)

        row(app, "Harbor City").tap()
        XCTAssertTrue(app.staticTexts["Next Episode"].waitForExistence(timeout: 5))

        app.segmentedControls.buttons["Watched"].tap()
        XCTAssertTrue(app.segmentedControls.buttons["Watched"].isSelected)

        let platformField = app.textFields["platformField"]
        platformField.tap()
        platformField.typeText("Plex\n")
        app.navigationBars.buttons["BackButton"].tap()

        XCTAssertTrue(row(app, "Harbor City").waitForNonExistence(timeout: 5))
        app.tabBars.buttons["Watched"].tap()
        let harborCity = row(app, "Harbor City")
        XCTAssertTrue(harborCity.waitForExistence(timeout: 5))
        XCTAssertTrue(harborCity.label.contains("Plex"), "Custom platform replaces the catalog's: \(harborCity.label)")
    }

    @MainActor
    func testRemovingAShowFromDetail() throws {
        let app = launch(seeded: true)

        row(app, "Paper Moons").tap()
        let remove = app.buttons["removeShowButton"]
        scroll(app, toReveal: remove)
        remove.tap()
        let confirm = app.buttons.matching(
            NSPredicate(format: "label == %@ AND identifier != %@", "Remove Show", "removeShowButton")
        ).firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()

        XCTAssertTrue(app.navigationBars["Watching"].waitForExistence(timeout: 5))
        XCTAssertTrue(row(app, "Paper Moons").waitForNonExistence(timeout: 5))
    }

    // MARK: - Helpers

    @MainActor
    private func launch(seeded: Bool) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"] + (seeded ? ["-seed-library"] : [])
        app.launch()
        return app
    }

    /// Scrolls the main list until `element` is on screen; lists only load rows near the viewport.
    @MainActor
    private func scroll(
        _ app: XCUIApplication, toReveal element: XCUIElement, file: StaticString = #filePath, line: UInt = #line
    ) {
        for _ in 0..<6 where !(element.exists && element.isHittable) {
            app.collectionViews.firstMatch.swipeUp()
        }
        XCTAssertTrue(element.isHittable, "Couldn't scroll to \(element)", file: file, line: line)
    }

    /// A list row, whose accessibility label starts with the show's name.
    @MainActor
    private func row(_ app: XCUIApplication, _ name: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
    }
}
