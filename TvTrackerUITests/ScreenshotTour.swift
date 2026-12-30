import XCTest

/// Captures every main screen as test attachments, for visual review and App Store screenshots.
/// Run it once per appearance (`xcrun simctl ui <device> appearance dark`) and export the images
/// with `xcrun xcresulttool export attachments`.
final class ScreenshotTour: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testCaptureScreens() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-seed-library"]
        app.launch()

        XCTAssertTrue(app.navigationBars["Watching"].waitForExistence(timeout: 5))
        snapshot(app, "1-watching")

        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Harbor City")).firstMatch.tap()
        XCTAssertTrue(app.buttons["markNextWatchedButton"].waitForExistence(timeout: 5))
        snapshot(app, "2-detail")
        app.collectionViews.firstMatch.swipeUp()
        snapshot(app, "3-detail-bottom")
        app.navigationBars.buttons["BackButton"].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "The Quiet Hours")).firstMatch.tap()
        let allOffers = app.descendants(matching: .any)["allOffersLink"]
        for _ in 0..<4 where !allOffers.isHittable { app.collectionViews.firstMatch.swipeUp() }
        snapshot(app, "3b-where-to-watch")
        app.navigationBars.buttons["BackButton"].tap()
        app.selectTab("Calendar")
        XCTAssertTrue(app.staticTexts["periodTitle"].waitForExistence(timeout: 5))
        snapshot(app, "4-calendar-month")
        app.segmentedControls.buttons["Week"].tap()
        snapshot(app, "5-calendar-week")
        app.segmentedControls.buttons["Day"].tap()
        app.buttons["nextPeriodButton"].tap()
        snapshot(app, "6-calendar-day")
        app.buttons["planButton"].tap()
        XCTAssertTrue(app.buttons["savePlanButton"].waitForExistence(timeout: 5))
        snapshot(app, "6b-plan-sheet")
        app.buttons["Cancel"].firstMatch.tap()
        app.buttons["todayButton"].tap()

        app.buttons["settingsButton"].tap()
        XCTAssertTrue(app.switches["alertsToggle"].waitForExistence(timeout: 5))
        snapshot(app, "7-settings")
        app.buttons["closeSettingsButton"].tap()

        app.selectTab("Watchlist")
        XCTAssertTrue(app.navigationBars["Watchlist"].waitForExistence(timeout: 5))
        snapshot(app, "8a-watchlist")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Copper Coast")).firstMatch.tap()
        XCTAssertTrue(app.buttons["markNextWatchedButton"].waitForExistence(timeout: 5))
        snapshot(app, "8b-watchlist-detail")
        let guideLink = app.buttons["episodeGuideLink"]
        for _ in 0..<4 where !guideLink.isHittable { app.collectionViews.firstMatch.swipeUp() }
        guideLink.tap()
        XCTAssertTrue(app.staticTexts["Chapter 1"].waitForExistence(timeout: 5))
        snapshot(app, "8c-episode-guide")
        app.navigationBars.buttons["BackButton"].tap()
        app.navigationBars.buttons["BackButton"].tap()

        app.selectTab("Watched")
        XCTAssertTrue(app.navigationBars["Watched"].waitForExistence(timeout: 5))
        snapshot(app, "8d-watched")
        app.buttons["yearFilter"].tap()
        snapshot(app, "8e-watched-year-filter")
        app.buttons["All Years"].tap()

        // A show that is coming back, then a finished show moved back to Watching.
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Lantern Street")).firstMatch.tap()
        XCTAssertTrue(app.buttons["watchAgainButton"].waitForExistence(timeout: 5))
        snapshot(app, "8d-watched-detail")
        app.navigationBars.buttons["BackButton"].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Ember Falls")).firstMatch.tap()
        app.segmentedControls.buttons["Watching"].tap()
        app.navigationBars.buttons["BackButton"].tap()
        app.selectTab("Watching")
        let moveToWatched = app.buttons.matching(identifier: "move-1009")
            .matching(NSPredicate(format: "label == %@", "Move to Watched")).firstMatch
        for _ in 0..<6 where !(moveToWatched.exists && moveToWatched.isHittable) {
            app.collectionViews.firstMatch.swipeUp()
        }
        snapshot(app, "8d-watching-finished")
        moveToWatched.tap()
        app.selectTab("Watched")

        app.buttons["settingsButton"].tap()
        let developerMenu = app.buttons["developerMenuLink"]
        for _ in 0..<3 where !developerMenu.isHittable { app.collectionViews.firstMatch.swipeUp() }
        developerMenu.tap()
        app.buttons["networkTrafficLink"].tap()
        XCTAssertTrue(app.staticTexts["429"].waitForExistence(timeout: 5))
        snapshot(app, "8f-network-traffic")
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "/search/shows")).firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Response Body"].waitForExistence(timeout: 5))
        snapshot(app, "8g-network-request")
        app.navigationBars.buttons["BackButton"].tap()
        app.navigationBars.buttons["BackButton"].tap()
        app.buttons["widgetPreviewLink"].tap()
        XCTAssertTrue(app.navigationBars["Widget Preview"].waitForExistence(timeout: 5))
        snapshot(app, "8h-widget-preview")
        // Each widget alone, for the marketing images in docs/media.
        for widget in ["smallWidgetPreview", "mediumWidgetPreview", "lockScreenWidgetPreview"] {
            let element = app.descendants(matching: .any)[widget]
            XCTAssertTrue(element.waitForExistence(timeout: 5))
            snapshot(element, "8h-\(widget)")
        }
        app.navigationBars.buttons["BackButton"].tap()
        app.navigationBars.buttons["BackButton"].tap()
        app.buttons["closeSettingsButton"].tap()

        app.selectTab("Search")
        snapshot(app, "9-search-empty")
        let searchField = app.searchFields.firstMatch
        searchField.tap()
        searchField.typeText("a")
        let result = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Harbor City")).firstMatch
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        searchField.typeText("\n")
        snapshot(app, "10-search-results")
    }

    @MainActor
    private func snapshot(_ element: XCUIElement, _ name: String) {
        let attachment = XCTAttachment(screenshot: element.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

extension XCUIApplication {
    /// Switches tabs, first expanding the tab bar if scrolling minimized it.
    @MainActor
    func selectTab(_ name: String) {
        let button = tabBars.buttons[name]
        // A minimized tab bar isn't in the accessibility tree on every iOS version. Tap the icon that
        // stays at the bottom leading corner, as a person does, to expand it.
        if !button.waitForExistence(timeout: 1) {
            coordinate(withNormalizedOffset: CGVector(dx: 0.13, dy: 0.94)).tap()
        } else if button.value as? String == "Collapsed" {
            button.tap()
        }
        XCTAssertTrue(button.waitForExistence(timeout: 5), "The tab bar didn't expand")
        button.tap()
    }
}
