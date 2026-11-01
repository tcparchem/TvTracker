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
        XCTAssertTrue(app.staticTexts["Next Episode"].waitForExistence(timeout: 5))
        snapshot(app, "2-detail")
        app.collectionViews.firstMatch.swipeUp()
        snapshot(app, "3-detail-bottom")
        app.navigationBars.buttons["BackButton"].tap()
        // Scrolling minimized the tab bar; tapping the collapsed tab expands it again.
        let currentTab = app.tabBars.buttons["Watching"]
        if currentTab.value as? String == "Collapsed" { currentTab.tap() }

        app.tabBars.buttons["Watched"].tap()
        XCTAssertTrue(app.navigationBars["Watched"].waitForExistence(timeout: 5))
        snapshot(app, "4-watched")

        app.tabBars.buttons["Search"].tap()
        snapshot(app, "5-search-empty")
        let searchField = app.searchFields.firstMatch
        searchField.tap()
        searchField.typeText("a")
        let result = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Harbor City")).firstMatch
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        searchField.typeText("\n")
        snapshot(app, "6-search-results")
    }

    @MainActor
    private func snapshot(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
