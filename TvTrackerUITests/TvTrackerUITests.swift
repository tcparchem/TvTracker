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
        app.selectTab("Watching")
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
        // No episode is checked off, so the six released episodes of the ongoing season are behind.
        XCTAssertTrue(row(app, "Signal Fire").label.contains("6 behind"), row(app, "Signal Fire").label)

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

        app.selectTab("Watched")
        XCTAssertTrue(row(app, "Signal Fire").waitForExistence(timeout: 5))
        XCTAssertTrue(row(app, "Lantern Street").exists, "Seeded watched show is listed")
    }

    @MainActor
    func testDetailChangesStatusAndPlatform() throws {
        let app = launch(seeded: true)

        row(app, "Harbor City").tap()
        XCTAssertTrue(app.segmentedControls.buttons["Watched"].waitForExistence(timeout: 5))

        app.segmentedControls.buttons["Watched"].tap()
        XCTAssertTrue(app.segmentedControls.buttons["Watched"].isSelected)

        let platformField = app.textFields["platformField"]
        scroll(app, toReveal: platformField)
        platformField.tap()
        platformField.typeText("Plex\n")
        app.navigationBars.buttons["BackButton"].tap()

        XCTAssertTrue(row(app, "Harbor City").waitForNonExistence(timeout: 5))
        app.selectTab("Watched")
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

    @MainActor
    func testCalendarSwitchesBetweenMonthWeekAndDay() throws {
        let app = launch(seeded: true)
        app.selectTab("Calendar")

        // Month view starts on today, and today's episode is listed under the grid.
        XCTAssertTrue(app.staticTexts["periodTitle"].waitForExistence(timeout: 5))
        XCTAssertTrue(row(app, "Northern Lights").waitForExistence(timeout: 5))

        app.segmentedControls.buttons["Week"].tap()
        // Late in the week, today's releases are below the screen.
        scroll(app, toReveal: row(app, "Northern Lights"))

        let day = app.segmentedControls.buttons["Day"]
        for _ in 0..<6 where !(day.exists && day.isHittable) { app.collectionViews.firstMatch.swipeDown() }
        day.tap()
        XCTAssertTrue(row(app, "Northern Lights").waitForExistence(timeout: 5))
        XCTAssertFalse(row(app, "Signal Fire").exists, "Day view shows only today")

        app.buttons["nextPeriodButton"].tap()
        XCTAssertTrue(row(app, "Signal Fire").waitForExistence(timeout: 5), "Signal Fire airs tomorrow")
        XCTAssertFalse(row(app, "Northern Lights").exists)

        app.buttons["todayButton"].tap()
        XCTAssertTrue(row(app, "Northern Lights").waitForExistence(timeout: 5))

        row(app, "Northern Lights").tap()
        XCTAssertTrue(app.segmentedControls.buttons["Watching"].waitForExistence(timeout: 5), "Rows open the show")
    }

    /// The readable column must keep the system list margins on iPhone.
    /// Content that has no row insets, such as the calendar controls, must not touch the screen edges.
    @MainActor
    func testListContentKeepsTheSystemMarginsOnIPhone() throws {
        let app = launch(seeded: true)
        app.selectTab("Calendar")

        let previous = app.buttons["previousPeriodButton"]
        let next = app.buttons["nextPeriodButton"]
        XCTAssertTrue(previous.waitForExistence(timeout: 5))
        let screen = app.windows.firstMatch.frame
        XCTAssertGreaterThanOrEqual(
            previous.frame.minX - screen.minX, 16, "The previous button touches the leading edge")
        XCTAssertGreaterThanOrEqual(screen.maxX - next.frame.maxX, 16, "The next button touches the trailing edge")
    }

    @MainActor
    func testSettingsControlNewEpisodeAlerts() throws {
        let app = launch(seeded: true)

        app.buttons["settingsButton"].tap()
        let alertsToggle = app.switches["alertsToggle"]
        XCTAssertTrue(alertsToggle.waitForExistence(timeout: 5))
        XCTAssertEqual(alertsToggle.value as? String, "1", "Alerts are on by default")
        XCTAssertTrue(app.buttons["alertTimingPicker"].exists || app.staticTexts["Alert Me"].exists)

        alertsToggle.switches.firstMatch.tap()
        XCTAssertEqual(alertsToggle.value as? String, "0")
        XCTAssertFalse(app.staticTexts["Alert Me"].exists, "Timing options hide when alerts are off")

        let seasonAlerts = app.switches["seasonAlertsToggle"]
        XCTAssertTrue(seasonAlerts.exists)
        XCTAssertEqual(seasonAlerts.value as? String, "1", "New season alerts are on by default")
        let planReminders = app.switches["planRemindersToggle"]
        XCTAssertTrue(planReminders.exists)
        XCTAssertEqual(planReminders.value as? String, "1", "Plan reminders are on by default")

        app.buttons["closeSettingsButton"].tap()
        XCTAssertTrue(app.navigationBars["Watching"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testShowAlertsCanBeTurnedOffPerShow() throws {
        let app = launch(seeded: true)

        row(app, "Harbor City").tap()
        let toggle = app.switches["showAlertsToggle"]
        scroll(app, toReveal: toggle)
        // The tab bar floats over the bottom of the list. Bring the switch clear of it before the tap.
        for _ in 0..<3 where toggle.frame.maxY > app.frame.height - 120 {
            app.collectionViews.firstMatch.swipeUp(velocity: .slow)
        }
        XCTAssertEqual(toggle.value as? String, "1")

        // The switch is at the trailing edge; a tap on the middle of the row doesn't flip it.
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()

        XCTAssertEqual(toggle.value as? String, "0")
    }

    @MainActor
    func testFriendRecommendationGoesOnTheWatchlist() throws {
        let app = launch(seeded: false)

        app.selectTab("Search")
        let searchField = app.searchFields.firstMatch
        XCTAssertTrue(searchField.waitForExistence(timeout: 5))
        searchField.tap()
        searchField.typeText("Copper")
        let addButton = app.buttons["add-1008"]
        XCTAssertTrue(addButton.waitForExistence(timeout: 5))
        addButton.press(forDuration: 1)
        app.buttons["Add to Watchlist…"].tap()

        let nameField = app.alerts.textFields.firstMatch
        XCTAssertTrue(nameField.waitForExistence(timeout: 5))
        nameField.typeText("Sam")
        app.alerts.buttons["Add to Watchlist"].tap()
        XCTAssertTrue(app.buttons["add-1008"].waitForNonExistence(timeout: 5))

        // The alert takes focus from the search field; dismiss the keyboard if it's still up.
        if app.keyboards.firstMatch.exists { app.buttons["Close"].firstMatch.tap() }
        app.selectTab("Watchlist")
        let copperCoast = row(app, "Copper Coast")
        XCTAssertTrue(copperCoast.waitForExistence(timeout: 5))
        XCTAssertTrue(copperCoast.label.contains("From Sam"), copperCoast.label)

        copperCoast.swipeRight()
        app.collectionViews.buttons["Start Watching"].tap()
        XCTAssertTrue(copperCoast.waitForNonExistence(timeout: 5))
        app.selectTab("Watching")
        XCTAssertTrue(row(app, "Copper Coast").waitForExistence(timeout: 5))
    }

    @MainActor
    func testEpisodeGuideCoversEverySeasonOfAFinishedShow() throws {
        let app = launch(seeded: true)

        app.selectTab("Watchlist")
        row(app, "Copper Coast").tap()
        let guideLink = app.buttons["episodeGuideLink"]
        scroll(app, toReveal: guideLink)
        XCTAssertTrue(guideLink.label.contains("3 Seasons"), guideLink.label)
        guideLink.tap()

        XCTAssertTrue(app.buttons["season-1"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["season-1"].isSelected, "Starts on the season of the next episode to watch")
        XCTAssertTrue(seasonHeader(app, 1).waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Chapter 1"].waitForExistence(timeout: 5))

        app.buttons["season-3"].tap()
        XCTAssertTrue(app.buttons["season-3"].isSelected)
        XCTAssertTrue(seasonHeader(app, 3).waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Episode 1"].waitForExistence(timeout: 5), "Later titles are spoilers")
    }

    @MainActor
    func testWhereToWatchListsServicesAndSetsThePlatform() throws {
        let app = launch(seeded: true)

        row(app, "Northern Lights").tap()
        let provider = app.descendants(matching: .any)["provider-350"]
        scroll(app, toReveal: provider)
        XCTAssertTrue(provider.label.contains("Apple TV+"), provider.label)
        XCTAssertFalse(provider.label.contains("Your platform"), provider.label)
        XCTAssertTrue(app.links["allOffersLink"].exists || app.buttons["allOffersLink"].exists)

        provider.press(forDuration: 1)
        app.buttons["Watch on Apple TV+"].tap()
        XCTAssertTrue(provider.label.contains("Your platform"), provider.label)
        let platformField = app.textFields["platformField"]
        scroll(app, toReveal: platformField)
        XCTAssertEqual(platformField.value as? String, "Apple TV+")

        app.navigationBars.buttons["BackButton"].tap()
        row(app, "Harbor City").tap()
        let noOffers = app.staticTexts["noStreamingOffers"]
        scroll(app, toReveal: noOffers)
        XCTAssertTrue(noOffers.exists)
    }

    @MainActor
    func testShowLinksToIMDb() throws {
        let app = launch(seeded: true)

        row(app, "Harbor City").tap()
        let imdbLink = app.descendants(matching: .any)["imdbLink"]
        scroll(app, toReveal: imdbLink)
        XCTAssertTrue(imdbLink.label.contains("IMDb"), imdbLink.label)
    }

    @MainActor
    func testTouchAndHoldMarksAShowWatched() throws {
        let app = launch(seeded: true)

        let signalFire = row(app, "Signal Fire")
        XCTAssertTrue(signalFire.waitForExistence(timeout: 5))
        signalFire.press(forDuration: 1)
        app.buttons["Mark Show as Watched"].tap()

        XCTAssertTrue(signalFire.waitForNonExistence(timeout: 5))
        app.selectTab("Watched")
        XCTAssertTrue(row(app, "Signal Fire").waitForExistence(timeout: 5))
    }

    @MainActor
    func testWatchedShowsCanBeSortedByNameOrFinishDate() throws {
        let app = launch(seeded: true)

        // Lantern Street was finished this year and Ember Falls last year.
        app.selectTab("Watched")
        let lantern = row(app, "Lantern Street")
        let ember = row(app, "Ember Falls")
        XCTAssertTrue(lantern.waitForExistence(timeout: 5))
        XCTAssertLessThan(lantern.frame.minY, ember.frame.minY, "Newest finish first")
        XCTAssertTrue(ember.label.contains("Finished"), ember.label)

        app.buttons["yearFilter"].tap()
        app.buttons["Name"].tap()
        XCTAssertTrue(ember.waitForExistence(timeout: 5))
        XCTAssertLessThan(ember.frame.minY, lantern.frame.minY)

        app.buttons["yearFilter"].tap()
        app.buttons["Recently Finished"].tap()
        XCTAssertTrue(lantern.waitForExistence(timeout: 5))
        XCTAssertLessThan(lantern.frame.minY, ember.frame.minY)
    }

    @MainActor
    func testWatchedShowsCanBeFilteredByYear() throws {
        let app = launch(seeded: true)
        let lastYear = String(Calendar.current.component(.year, from: .now) - 1)

        app.selectTab("Watched")
        XCTAssertTrue(row(app, "Lantern Street").waitForExistence(timeout: 5))
        XCTAssertTrue(row(app, "Ember Falls").exists)

        app.buttons["yearFilter"].tap()
        app.buttons[lastYear].tap()
        XCTAssertTrue(row(app, "Lantern Street").waitForNonExistence(timeout: 5), "Finished this year")
        XCTAssertTrue(row(app, "Ember Falls").exists, "Finished last year")
        XCTAssertTrue(app.staticTexts["Finished in \(lastYear)"].exists)

        app.buttons["yearFilter"].tap()
        app.buttons["All Years"].tap()
        XCTAssertTrue(row(app, "Lantern Street").waitForExistence(timeout: 5))
    }

    @MainActor
    func testDeveloperMenuShowsNetworkTraffic() throws {
        let app = launch(seeded: true)

        app.buttons["settingsButton"].tap()
        let developerMenu = app.buttons["developerMenuLink"]
        scroll(app, toReveal: developerMenu)
        developerMenu.tap()
        app.buttons["networkTrafficLink"].tap()

        let search = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "/search/shows")).firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["429"].exists, "Rate-limited requests stand out")
        search.tap()
        XCTAssertTrue(app.staticTexts["Response Body"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["copyCurlButton"].exists)

        app.navigationBars.buttons["BackButton"].tap()
        app.buttons["clearNetworkLogButton"].tap()
        XCTAssertTrue(app.staticTexts["No Requests Yet"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testMarkingTheNextEpisodeMovesTheShowOn() throws {
        let app = launch(seeded: true)

        // Glass Orchard has no new episodes, and the user is part way through it.
        let glassOrchard = row(app, "Glass Orchard")
        scroll(app, toReveal: glassOrchard)
        XCTAssertTrue(glassOrchard.label.contains("Up next S2 E4"), glassOrchard.label)
        glassOrchard.tap()

        let markNext = app.buttons["markNextWatchedButton"]
        XCTAssertTrue(markNext.waitForExistence(timeout: 5))
        XCTAssertTrue(markNext.label.contains("S2 E4"), markNext.label)
        markNext.tap()
        XCTAssertTrue(app.buttons["markNextWatchedButton"].label.contains("S2 E5"))
        XCTAssertTrue(app.descendants(matching: .any)["progressSummary"].label.contains("12 of 15"))

        app.buttons["markAllWatchedButton"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["caughtUpLabel"].waitForExistence(timeout: 5))

        // Nothing more is listed, so finishing it moved it to Watched.
        app.navigationBars.buttons["BackButton"].tap()
        XCTAssertTrue(app.navigationBars["Watching"].waitForExistence(timeout: 5))
        XCTAssertTrue(row(app, "Glass Orchard").waitForNonExistence(timeout: 5))
        app.selectTab("Watched")
        XCTAssertTrue(row(app, "Glass Orchard").waitForExistence(timeout: 5))
    }

    @MainActor
    func testShowPageOffersToWatchAReturningShow() throws {
        let app = launch(seeded: true)

        app.selectTab("Watched")
        row(app, "Lantern Street").tap()
        let watchAgain = app.buttons["watchAgainButton"]
        XCTAssertTrue(watchAgain.waitForExistence(timeout: 5))
        watchAgain.tap()

        XCTAssertTrue(watchAgain.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.segmentedControls.buttons["Watching"].isSelected)
    }

    @MainActor
    func testRowButtonsMoveShowsBetweenWatchingAndWatched() throws {
        let app = launch(seeded: true)

        // Lantern Street is watched and has a new episode coming. Ember Falls has ended.
        app.selectTab("Watched")
        let moveToWatching = moveButton(app, 1007, "Move to Watching")
        XCTAssertTrue(moveToWatching.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["move-1009"].exists, "An ended show has nothing to go back for")
        moveToWatching.tap()
        XCTAssertTrue(row(app, "Lantern Street").waitForNonExistence(timeout: 5))
        app.selectTab("Watching")
        XCTAssertTrue(row(app, "Lantern Street").waitForExistence(timeout: 5))

        // A finished show that is moved back to Watching offers the way out again.
        app.selectTab("Watched")
        row(app, "Ember Falls").tap()
        app.segmentedControls.buttons["Watching"].tap()
        app.navigationBars.buttons["BackButton"].tap()
        app.selectTab("Watching")
        let moveToWatched = moveButton(app, 1009, "Move to Watched")
        scroll(app, toReveal: moveToWatched)
        moveToWatched.tap()
        XCTAssertTrue(row(app, "Ember Falls").waitForNonExistence(timeout: 5))
        app.selectTab("Watched")
        XCTAssertTrue(row(app, "Ember Falls").waitForExistence(timeout: 5))
    }

    @MainActor
    func testEpisodeGuideChecksOffEpisodes() throws {
        let app = launch(seeded: true)

        // Harbor City: episode 1 watched, episode 2 aired, episode 3 not out yet.
        row(app, "Harbor City").tap()
        let guideLink = app.buttons["episodeGuideLink"]
        scroll(app, toReveal: guideLink)
        guideLink.tap()

        let first = app.buttons["episodeCheck-100401"]
        let second = app.buttons["episodeCheck-100402"]
        let third = app.buttons["episodeCheck-100403"]
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        XCTAssertEqual(first.label, "Watched")
        XCTAssertEqual(second.label, "Not watched")
        XCTAssertFalse(third.isEnabled, "Unreleased episodes can't be watched yet")

        second.tap()
        XCTAssertEqual(second.label, "Watched")
        first.tap()
        XCTAssertEqual(first.label, "Not watched")
    }

    @MainActor
    func testAlreadyWatchedMarksEveryEpisode() throws {
        let app = launch(seeded: false)

        app.selectTab("Search")
        let searchField = app.searchFields.firstMatch
        XCTAssertTrue(searchField.waitForExistence(timeout: 5))
        searchField.tap()
        searchField.typeText("Copper")
        let alreadyWatched = app.buttons["alreadyWatched-1008"]
        XCTAssertTrue(alreadyWatched.waitForExistence(timeout: 5))
        alreadyWatched.tap()
        XCTAssertTrue(alreadyWatched.waitForNonExistence(timeout: 5))

        if app.keyboards.firstMatch.exists { app.buttons["Close"].firstMatch.tap() }
        app.selectTab("Watched")
        row(app, "Copper Coast").tap()
        XCTAssertTrue(app.descendants(matching: .any)["caughtUpLabel"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["progressSummary"].label.contains("24 of 24"))
    }

    @MainActor
    func testCalendarFiltersReleasesAndPlans() throws {
        let app = launch(seeded: true)
        app.selectTab("Calendar")
        app.segmentedControls.buttons["Day"].tap()
        app.buttons["nextPeriodButton"].tap()

        // Tomorrow: Signal Fire airs, and the user plans to catch up on Glass Orchard S2 E4.
        let release = row(app, "Signal Fire")
        let plan = app.buttons["plan-1006-100604"]
        XCTAssertTrue(plan.waitForExistence(timeout: 5))
        XCTAssertTrue(release.exists)

        app.buttons["releasesFilter"].tap()
        XCTAssertTrue(release.waitForNonExistence(timeout: 5), "Releases hidden")
        XCTAssertTrue(plan.exists)

        app.buttons["plansFilter"].tap()
        XCTAssertTrue(plan.exists, "The last filter can't be turned off")

        app.buttons["releasesFilter"].tap()
        app.buttons["plansFilter"].tap()
        XCTAssertTrue(plan.waitForNonExistence(timeout: 5), "Plans hidden")
        XCTAssertTrue(release.waitForExistence(timeout: 5))
        app.buttons["plansFilter"].tap()
    }

    @MainActor
    func testPlanningAnEpisodeFromTheCalendar() throws {
        let app = launch(seeded: true)
        app.selectTab("Calendar")
        app.buttons["planButton"].tap()

        app.buttons["planShowPicker"].tap()
        app.buttons["Harbor City"].tap()
        let episodePicker = app.buttons["planEpisodePicker"]
        XCTAssertTrue(episodePicker.waitForExistence(timeout: 5))
        let episode = episodePicker.value as? String ?? ""
        XCTAssertTrue(episode.contains("S1 E2"), "Starts with the next episode: \(episode)")
        app.buttons["savePlanButton"].tap()

        // The plan is on the selected day, today, at 8 PM.
        let plan = app.buttons["plan-1004-100402"]
        scroll(app, toReveal: plan)
        XCTAssertTrue(plan.label.contains("Planned"), plan.label)

        plan.tap()
        XCTAssertTrue(app.navigationBars["Edit Plan"].waitForExistence(timeout: 5))
        app.buttons["removePlanButton"].tap()
        XCTAssertTrue(plan.waitForNonExistence(timeout: 5))
    }

    @MainActor
    func testPlanningTheNextEpisodeFromTheShowPage() throws {
        let app = launch(seeded: true)

        row(app, "Harbor City").tap()
        let planNext = app.buttons["planNextButton"]
        XCTAssertTrue(planNext.waitForExistence(timeout: 5))
        XCTAssertTrue(planNext.label.contains("Plan to Watch S1 E2"), planNext.label)
        planNext.tap()

        XCTAssertTrue(app.navigationBars["Plan to Watch"].waitForExistence(timeout: 5))
        XCTAssertTrue((app.buttons["planShowPicker"].value as? String ?? "").contains("Harbor City"))
        app.buttons["savePlanButton"].tap()

        XCTAssertTrue(app.buttons["planNextButton"].label.contains("Planned"), app.buttons["planNextButton"].label)
    }

    @MainActor
    func testPlanningAnUpcomingEpisodeSuggestsItsReleaseDay() throws {
        let app = launch(seeded: true)

        // Harbor City's episode 3 comes out five days from now, at 8 PM.
        row(app, "Harbor City").tap()
        let guideLink = app.buttons["episodeGuideLink"]
        scroll(app, toReveal: guideLink)
        guideLink.tap()
        let episode = app.staticTexts["Episode 3"]
        XCTAssertTrue(episode.waitForExistence(timeout: 5))
        episode.press(forDuration: 1)
        app.buttons["Plan to Watch…"].tap()
        XCTAssertTrue(app.buttons["savePlanButton"].waitForExistence(timeout: 5))
        app.buttons["savePlanButton"].tap()

        let calendar = Calendar.current
        let day = try XCTUnwrap(calendar.date(byAdding: .day, value: 5, to: .now))
        let release = try XCTUnwrap(calendar.date(bySettingHour: 20, minute: 0, second: 0, of: day))
        let expected = "Planned \(release.formatted(.dateTime.weekday().month().day().hour().minute()))"
        let planned = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", expected))
        XCTAssertTrue(planned.firstMatch.waitForExistence(timeout: 5), "Planned for the release day: \(expected)")
    }

    @MainActor
    func testSpoilersStayHiddenUntilRevealed() throws {
        let app = launch(seeded: true)

        // Harbor City: episode 1 watched, episode 2 next, episode 3 would be a spoiler.
        row(app, "Harbor City").tap()
        let guideLink = app.buttons["episodeGuideLink"]
        scroll(app, toReveal: guideLink)
        guideLink.tap()

        XCTAssertTrue(app.staticTexts["Chapter 2"].waitForExistence(timeout: 5), "The next episode stays visible")
        XCTAssertFalse(app.staticTexts["Chapter 3"].exists)
        XCTAssertTrue(app.staticTexts["Episode 3"].exists)
        let hint = app.descendants(matching: .any).matching(identifier: "spoilerHint-100403").firstMatch
        XCTAssertTrue(hint.exists)

        hint.tap()
        XCTAssertTrue(app.staticTexts["Chapter 3"].waitForExistence(timeout: 5), "Tapping reveals one episode")
        XCTAssertFalse(app.staticTexts["Chapter 4"].exists)
    }

    @MainActor
    func testSpoilerHidingCanBeTurnedOff() throws {
        let app = launch(seeded: true)

        app.buttons["settingsButton"].tap()
        let toggle = app.switches["hideSpoilersToggle"]
        scroll(app, toReveal: toggle)
        XCTAssertEqual(toggle.value as? String, "1", "On by default")
        // The switch is at the trailing edge; a tap on the middle of the row doesn't flip it.
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        app.buttons["closeSettingsButton"].tap()

        row(app, "Harbor City").tap()
        let guideLink = app.buttons["episodeGuideLink"]
        scroll(app, toReveal: guideLink)
        guideLink.tap()
        XCTAssertTrue(app.staticTexts["Chapter 3"].waitForExistence(timeout: 5))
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

    /// The episode guide's header for a season, such as "Season 3 · 2026 · 8 episodes".
    @MainActor
    private func seasonHeader(_ app: XCUIApplication, _ number: Int) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Season \(number) ·")).firstMatch
    }

    /// The move button in a row. The row itself takes the same identifier, so match the label too.
    @MainActor
    private func moveButton(_ app: XCUIApplication, _ showID: Int, _ label: String) -> XCUIElement {
        app.buttons.matching(identifier: "move-\(showID)").matching(NSPredicate(format: "label == %@", label))
            .firstMatch
    }

    /// A list row, whose accessibility label starts with the show's name.
    @MainActor
    private func row(_ app: XCUIApplication, _ name: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
    }
}
