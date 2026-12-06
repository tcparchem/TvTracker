import Foundation
import SwiftData
import Testing

@testable import TrackerKit

@MainActor
@Suite("Show library")
struct ShowLibraryTests {
    private let container: ModelContainer
    private let catalog: StubCatalog
    private let library: ShowLibrary
    private let now = Date.iso("2026-11-01T12:00:00Z")

    init() throws {
        container = try TrackerStore.makeContainer(inMemory: true)
        catalog = StubCatalog()
        let now = now
        library = ShowLibrary(modelContext: container.mainContext, catalog: catalog, now: { now })
    }

    private func allShows() throws -> [TrackedShow] {
        try container.mainContext.fetch(FetchDescriptor<TrackedShow>(sortBy: [SortDescriptor(\.showID)]))
    }

    @Test func trackingAShowFetchesItsEpisodes() async throws {
        let next = Episode.sample(id: 10, airstamp: now.addingTimeInterval(86400))
        catalog.setShow(.sample(id: 1, nextEpisode: next))

        let show = await library.track(.sample(id: 1), as: .watching)

        #expect(show.watchStatus == .watching)
        #expect(show.addedAt == now)
        #expect(show.nextEpisode == next)
        #expect(show.nextAirstamp == next.airstamp)
        #expect(show.lastRefreshedAt == now)
        #expect(try allShows().count == 1)
    }

    @Test func trackingKeepsTheShowWhenTheCatalogFails() async throws {
        catalog.setFailure(.offline, for: 1)

        let show = await library.track(.sample(id: 1, name: "Offline Show"), as: .watched)

        #expect(show.name == "Offline Show")
        #expect(show.watchStatus == .watched)
        #expect(show.lastRefreshedAt == nil)
        #expect(try allShows().map(\.showID) == [1])
    }

    @Test func trackingAnExistingShowOnlyUpdatesItsStatus() async throws {
        catalog.setShow(.sample(id: 1))
        await library.track(.sample(id: 1), as: .watching)

        await library.track(.sample(id: 1), as: .watched)

        #expect(try allShows().count == 1)
        #expect(library.trackedShow(id: 1)?.watchStatus == .watched)
        #expect(catalog.requestedIDs == [1])
    }

    @Test func settingStatusRecordsWhenItChanged() async throws {
        catalog.setShow(.sample(id: 1))
        var currentDate = now
        let library = ShowLibrary(modelContext: container.mainContext, catalog: catalog, now: { currentDate })
        let show = await library.track(.sample(id: 1), as: .watching)

        currentDate = now.addingTimeInterval(60)
        library.setStatus(.watched, for: show)
        #expect(show.watchStatus == .watched)
        #expect(show.statusChangedAt == currentDate)

        currentDate = now.addingTimeInterval(120)
        library.setStatus(.watched, for: show)
        #expect(show.statusChangedAt == now.addingTimeInterval(60), "Unchanged status keeps its date")
    }

    @Test func customPlatformOverridesTheCatalog() async throws {
        catalog.setShow(.sample(id: 1, platform: Platform(name: "FX", kind: .network)))
        let show = await library.track(.sample(id: 1), as: .watching)

        library.setCustomPlatformName("  Hulu ", for: show)
        #expect(show.displayPlatformName == "Hulu")
        #expect(show.catalogPlatform == Platform(name: "FX", kind: .network))

        library.setCustomPlatformName("   ", for: show)
        #expect(show.customPlatformName == nil)
        #expect(show.displayPlatformName == "FX")
    }

    @Test func refreshKeepsUserData() async throws {
        catalog.setShow(.sample(id: 1))
        let show = await library.track(.sample(id: 1), as: .watched)
        library.setCustomPlatformName("Plex", for: show)

        catalog.setShow(.sample(id: 1, name: "Renamed"))
        try await library.refresh(show)

        #expect(show.name == "Renamed")
        #expect(show.customPlatformName == "Plex")
        #expect(show.watchStatus == .watched)
    }

    @Test func removingAShowDeletesIt() async throws {
        catalog.setShow(.sample(id: 1))
        let show = await library.track(.sample(id: 1), as: .watching)

        library.remove(show)

        #expect(try allShows().isEmpty)
        #expect(library.trackedShow(id: 1) == nil)
    }

    @Test func refreshOnlyFetchesStaleShows() async throws {
        for id in 1...3 { catalog.setShow(.sample(id: id)) }
        var currentDate = now
        let library = ShowLibrary(modelContext: container.mainContext, catalog: catalog, now: { currentDate })
        for id in 1...3 { await library.track(.sample(id: id), as: .watching) }
        // Show 2 was refreshed long ago; the others are fresh.
        try #require(library.trackedShow(id: 2)).lastRefreshedAt = now.addingTimeInterval(-7 * 3600)
        currentDate = now.addingTimeInterval(60)

        await library.refreshShows()

        #expect(catalog.requestedIDs == [1, 2, 3, 2])
        #expect(library.trackedShow(id: 2)?.lastRefreshedAt == currentDate)
        #expect(library.lastRefreshError == nil)
        #expect(!library.isRefreshing)
    }

    @Test func forcedRefreshFetchesEverything() async throws {
        for id in 1...3 { catalog.setShow(.sample(id: id)) }
        for id in 1...3 { await library.track(.sample(id: id), as: .watching) }

        await library.refreshShows(force: true)

        #expect(catalog.requestedIDs.sorted() == [1, 1, 2, 2, 3, 3])
    }

    @Test func refreshLimitsConcurrentRequests() async throws {
        let catalog = StubCatalog(delay: .milliseconds(20))
        for id in 1...10 { catalog.setShow(.sample(id: id)) }
        let library = ShowLibrary(
            modelContext: container.mainContext,
            catalog: catalog,
            maxConcurrentRequests: 3,
            now: { .now }
        )
        for id in 1...10 {
            container.mainContext.insert(TrackedShow(details: .sample(id: id), status: .watching, addedAt: now))
        }

        await library.refreshShows()

        #expect(Set(catalog.requestedIDs) == Set(1...10))
        #expect(catalog.maxInFlight <= 3)
        #expect(try allShows().allSatisfy { $0.lastRefreshedAt != nil })
    }

    @Test func refreshReportsFailuresAndUpdatesTheRest() async throws {
        catalog.setShow(.sample(id: 1, name: "Updated"))
        catalog.setFailure(.server(statusCode: 500), for: 2)
        container.mainContext.insert(TrackedShow(details: .sample(id: 1), status: .watching, addedAt: now))
        container.mainContext.insert(TrackedShow(details: .sample(id: 2), status: .watching, addedAt: now))

        await library.refreshShows()

        #expect(library.lastRefreshError == .server(statusCode: 500))
        #expect(library.trackedShow(id: 1)?.name == "Updated")
        #expect(library.trackedShow(id: 2)?.lastRefreshedAt == nil)
    }

    @Test func refreshWithNothingStaleClearsThePreviousError() async throws {
        catalog.setFailure(.offline, for: 1)
        container.mainContext.insert(TrackedShow(details: .sample(id: 1), status: .watching, addedAt: now))
        await library.refreshShows()
        #expect(library.lastRefreshError == .offline)

        try #require(library.trackedShow(id: 1)).lastRefreshedAt = now
        await library.refreshShows()

        #expect(library.lastRefreshError == nil)
    }

    @Test func statusPredicateFiltersShows() async throws {
        container.mainContext.insert(TrackedShow(details: .sample(id: 1), status: .watching, addedAt: now))
        container.mainContext.insert(TrackedShow(details: .sample(id: 2), status: .watched, addedAt: now))

        let watched = try container.mainContext.fetch(FetchDescriptor(predicate: TrackedShow.predicate(for: .watched)))

        #expect(watched.map(\.showID) == [2])
    }

    @Test func episodesPersistAcrossContexts() async throws {
        let container = try TrackerStore.makeContainer(inMemory: true)
        let next = Episode.sample(id: 42, season: 3, number: 9, airstamp: now, airdate: "2026-11-01", hasAirtime: false)
        let context = ModelContext(container)
        context.insert(TrackedShow(details: .sample(id: 1, nextEpisode: next), status: .watching, addedAt: now))
        try context.save()

        let fetched = try ModelContext(container).fetch(FetchDescriptor<TrackedShow>())

        #expect(fetched.first?.nextEpisode == next)
        #expect(fetched.first?.airingSlot == ShowDetails.sample().airingSlot)
    }

    @Test func refreshStoresSeasonEpisodes() async throws {
        let next = Episode.sample(id: 2, airstamp: now.addingTimeInterval(86_400))
        let episodes = [Episode.sample(id: 1, airstamp: now.addingTimeInterval(-86_400)), next]
        catalog.setShow(.sample(id: 1, nextEpisode: next, episodes: episodes))

        let show = await library.track(.sample(id: 1), as: .watching)

        #expect(show.episodes == episodes)
        #expect(show.knownEpisodes.map(\.id) == [1, 2])
    }

    @Test func knownEpisodesIncludeNextAndPreviousWithoutDuplicates() {
        let previous = Episode.sample(id: 1, airstamp: now.addingTimeInterval(-86_400))
        let next = Episode.sample(id: 3, airstamp: now.addingTimeInterval(86_400))
        let middle = Episode.sample(id: 2, airstamp: now)
        let show = TrackedShow(
            details: .sample(id: 1, nextEpisode: next, previousEpisode: previous, episodes: [next, middle]),
            status: .watching,
            addedAt: now
        )

        #expect(show.knownEpisodes.map(\.id) == [1, 2, 3])
    }

    @Test func changesAreReported() async throws {
        catalog.setShow(.sample(id: 1))
        var changes = 0
        library.onChange = { changes += 1 }

        let show = await library.track(.sample(id: 1), as: .watching)
        let afterTracking = changes
        library.setNotificationsEnabled(false, for: show)

        #expect(afterTracking >= 1)
        #expect(changes == afterTracking + 1)
        #expect(!show.notificationsEnabled)
    }

    @Test func watchlistShowsRememberWhoRecommendedThem() async throws {
        catalog.setShow(.sample(id: 1))

        let show = await library.track(.sample(id: 1), as: .wantToWatch, recommendedBy: "  Sam ")

        #expect(show.watchStatus == .wantToWatch)
        #expect(show.recommendedBy == "Sam")

        await library.track(.sample(id: 1), as: .watching)
        #expect(show.watchStatus == .watching)
        #expect(show.recommendedBy == "Sam", "Starting a show keeps the recommendation")

        library.setRecommendedBy("", for: show)
        #expect(show.recommendedBy == nil)
    }

    @Test func refreshStoresSeasonsAndIMDbID() async throws {
        let seasons = [SeasonSummary(id: 10, number: 1), SeasonSummary(id: 20, number: 2)]
        catalog.setShow(.sample(id: 1, seasons: seasons, imdbID: "tt4574334"))

        let show = await library.track(.sample(id: 1), as: .watched)

        #expect(show.seasons == seasons)
        #expect(show.imdbURL == URL(string: "https://www.imdb.com/title/tt4574334/"))
    }

    @Test func refreshReportsNewSeasons() async throws {
        catalog.setShow(.sample(id: 1, name: "Severance", seasons: [SeasonSummary(id: 10, number: 2)]))
        var reported: [ShowEvent] = []
        library.onShowEvents = { reported += $0 }
        let show = await library.track(.sample(id: 1), as: .watched)
        #expect(reported.isEmpty, "Adding a show sets the baseline")

        catalog.setShow(
            .sample(
                id: 1, name: "Severance", seasons: [SeasonSummary(id: 10, number: 2), SeasonSummary(id: 20, number: 3)])
        )
        try await library.refresh(show)

        #expect(
            reported == [ShowEvent(showID: 1, showName: "Severance", kind: .newSeason(number: 3, premiereDate: nil))])

        await library.refreshShows(force: true)
        #expect(reported.count == 1, "News is reported once")
    }

    @Test func batchRefreshReportsRenewalsTogether() async throws {
        for id in 1...2 {
            catalog.setShow(.sample(id: id, runStatus: .toBeDetermined, seasons: [SeasonSummary(id: id, number: 1)]))
            await library.track(.sample(id: id), as: .watched)
        }
        var batches: [[ShowEvent]] = []
        library.onShowEvents = { batches.append($0) }
        for id in 1...2 {
            catalog.setShow(.sample(id: id, runStatus: .running, seasons: [SeasonSummary(id: id, number: 1)]))
        }

        await library.refreshShows(force: true)

        #expect(batches.count == 1)
        #expect(batches.first?.map(\.kind) == [.renewed, .renewed])
    }

    // MARK: - Episode progress

    /// Three aired episodes and one upcoming.
    private var season: [Episode] {
        (1...4).map { number in
            .sample(
                id: number,
                season: 1,
                number: number,
                airstamp: now.addingTimeInterval(Double(number - 4) * 86_400 + 3600)
            )
        }
    }

    @Test func episodesCanBeCheckedOffAndCleared() async throws {
        catalog.setShow(.sample(id: 1, episodes: season))
        let show = await library.track(.sample(id: 1), as: .watching)

        library.setEpisode(2, watched: true, for: show)
        #expect(show.watchedEpisodeIDs == [2])
        #expect(library.progress(for: show).nextAiredUp?.id == 3)

        library.markNextEpisodeWatched(for: show)
        #expect(show.watchedEpisodeIDs == [2, 3])
        #expect(library.progress(for: show).isCaughtUp)

        library.setEpisode(2, watched: false, for: show)
        #expect(show.watchedEpisodeIDs == [3])

        library.clearProgress(for: show)
        #expect(show.watchedEpisodeIDs.isEmpty)
    }

    @Test func markingThroughAnEpisodeMarksEveryEarlierOne() async throws {
        catalog.setShow(.sample(id: 1, episodes: season))
        let show = await library.track(.sample(id: 1), as: .watching)

        library.markWatched(through: 3, for: show)

        #expect(show.watchedEpisodeIDs == [1, 2, 3])
    }

    @Test func markingAllWatchedSkipsUnreleasedEpisodes() async throws {
        catalog.setShow(.sample(id: 1, episodes: season))
        let show = await library.track(.sample(id: 1), as: .watching)

        library.markAllAiredEpisodesWatched(for: show)

        #expect(show.watchedEpisodeIDs == [1, 2, 3])
        #expect(show.watchStatus == .watching, "Episodes don't change the show's list")
    }

    @Test func markingAShowWatchedMarksItsReleasedEpisodes() async throws {
        catalog.setShow(.sample(id: 1, episodes: season))
        let show = await library.track(.sample(id: 1), as: .watching)

        library.setStatus(.watched, for: show)
        #expect(show.watchedEpisodeIDs == [1, 2, 3])

        library.setStatus(.watching, for: show)
        #expect(show.watchedEpisodeIDs == [1, 2, 3], "Moving back keeps progress")
    }

    @Test func addingAFinishedShowMarksEveryReleasedEpisode() async throws {
        catalog.setShow(.sample(id: 1, episodes: season))

        let show = await library.track(.sample(id: 1), as: .watched)

        #expect(show.watchedEpisodeIDs == [1, 2, 3])
        #expect(!show.marksAiredEpisodesWatchedOnRefresh)
    }

    @Test func finishedShowAddedOfflineIsFilledInOnTheNextRefresh() async throws {
        catalog.setFailure(.offline, for: 1)
        let show = await library.track(.sample(id: 1), as: .watched)
        #expect(show.watchedEpisodeIDs.isEmpty)
        #expect(show.marksAiredEpisodesWatchedOnRefresh)

        catalog.setShow(.sample(id: 1, episodes: season))
        await library.refreshShows()

        #expect(show.watchedEpisodeIDs == [1, 2, 3])
        #expect(!show.marksAiredEpisodesWatchedOnRefresh)
    }

    // MARK: - Finishing and returning

    /// Three released episodes and none announced after them.
    private var finishedSeason: [Episode] { Array(season.prefix(3)) }

    @Test func watchingTheLastEpisodeMovesTheShowToWatched() async throws {
        catalog.setShow(.sample(id: 1, episodes: finishedSeason))
        let show = await library.track(.sample(id: 1), as: .watching)

        library.markNextEpisodeWatched(for: show)
        library.markNextEpisodeWatched(for: show)
        #expect(show.watchStatus == .watching)

        library.markNextEpisodeWatched(for: show)
        #expect(show.watchStatus == .watched)
        #expect(show.statusChangedAt == now)
    }

    @Test func finishingAShowThatAwaitsRenewalMovesItToWatched() async throws {
        let seasons = [SeasonSummary(id: 10, number: 1, episodeCount: 3, premiereDate: "2026-10-01")]
        catalog.setShow(.sample(id: 1, episodes: finishedSeason, runStatus: .toBeDetermined, seasons: seasons))
        let show = await library.track(.sample(id: 1), as: .watching)

        library.markWatched(through: 3, for: show)

        #expect(show.watchStatus == .watched)
        #expect(library.comeback(of: show) == nil)
    }

    @Test func everyWayOfMarkingEpisodesCanFinishAShow() async throws {
        let marks: [(ShowLibrary, TrackedShow) -> Void] = [
            { $0.setEpisodes([1, 2, 3], watched: true, for: $1) },
            { $0.markWatched(through: 3, for: $1) },
            { $0.markAllAiredEpisodesWatched(for: $1) },
        ]
        for (index, mark) in marks.enumerated() {
            let id = index + 1
            catalog.setShow(.sample(id: id, episodes: finishedSeason))
            let show = await library.track(.sample(id: id), as: .watching)

            mark(library, show)

            #expect(show.watchStatus == .watched, "Way \(index)")
        }
    }

    @Test func finishingKeepsSkippedEpisodesUnwatched() async throws {
        catalog.setShow(.sample(id: 1, episodes: finishedSeason))
        let show = await library.track(.sample(id: 1), as: .watching)

        library.setEpisode(3, watched: true, for: show)

        #expect(show.watchStatus == .watched)
        #expect(show.watchedEpisodeIDs == [3])
    }

    @Test func aShowWithMoreEpisodesToComeStaysInWatching() async throws {
        catalog.setShow(.sample(id: 1, episodes: season))
        let show = await library.track(.sample(id: 1), as: .watching)

        library.markAllAiredEpisodesWatched(for: show)

        #expect(show.watchStatus == .watching)
        #expect(!library.isFinished(show))
    }

    @Test func aWatchlistShowDoesNotMoveByItself() async throws {
        catalog.setShow(.sample(id: 1, episodes: finishedSeason))
        let show = await library.track(.sample(id: 1), as: .wantToWatch)

        library.markAllAiredEpisodesWatched(for: show)

        #expect(show.watchStatus == .wantToWatch)
    }

    @Test func aFinishedShowMovedBackStaysInWatching() async throws {
        catalog.setShow(.sample(id: 1, episodes: finishedSeason))
        let show = await library.track(.sample(id: 1), as: .watched)
        library.setStatus(.watching, for: show)

        // Neither a refresh nor checking an old episode again finishes it a second time.
        try await library.refresh(show)
        library.setEpisode(1, watched: true, for: show)

        #expect(show.watchStatus == .watching)
        #expect(library.isFinished(show))
    }

    @Test func aShowWithoutLoadedEpisodesIsNotFinished() async throws {
        catalog.setFailure(.offline, for: 1)
        let show = await library.track(.sample(id: 1, episodes: finishedSeason), as: .watching)

        library.markAllAiredEpisodesWatched(for: show)

        #expect(show.watchStatus == .watching)
        #expect(!library.isFinished(show))
    }

    @Test func aWatchedShowReturnsWhenItGetsNewEpisodes() async throws {
        catalog.setShow(.sample(id: 1, episodes: finishedSeason))
        let show = await library.track(.sample(id: 1), as: .watched)
        #expect(library.comeback(of: show) == nil)

        catalog.setShow(.sample(id: 1, episodes: season))
        try await library.refresh(show)
        #expect(library.comeback(of: show) == .episodes(season[3]))
    }

    @Test func aRenewalWithoutEpisodesIsAReturn() async throws {
        let first = SeasonSummary(id: 10, number: 1, premiereDate: "2026-10-01")
        catalog.setShow(.sample(id: 1, episodes: finishedSeason, seasons: [first]))
        let show = await library.track(.sample(id: 1), as: .watched)
        #expect(library.comeback(of: show) == nil)

        catalog.setShow(
            .sample(id: 1, episodes: finishedSeason, seasons: [first, SeasonSummary(id: 20, number: 2)]))
        try await library.refresh(show)

        #expect(library.comeback(of: show) == .season(2))
    }

    @Test func anEndedShowDoesNotReturnForAnEmptySeason() async throws {
        let seasons = [SeasonSummary(id: 10, number: 1), SeasonSummary(id: 20, number: 2)]
        catalog.setShow(.sample(id: 1, episodes: finishedSeason, runStatus: .ended, seasons: seasons))

        let show = await library.track(.sample(id: 1), as: .watched)

        #expect(library.comeback(of: show) == nil)
    }

    // MARK: - Watch plans

    @Test func planningAnEpisodeAgainMovesThePlan() async throws {
        catalog.setShow(.sample(id: 1, episodes: season))
        let show = await library.track(.sample(id: 1), as: .wantToWatch)
        let saturday = now.addingTimeInterval(5 * 86_400)
        let friday = now.addingTimeInterval(4 * 86_400)

        let first = library.planToWatch(season[0], at: saturday, for: show)
        library.planToWatch(season[1], at: friday, for: show)
        let moved = library.planToWatch(season[0], at: friday.addingTimeInterval(3600), for: show)

        #expect(show.watchPlans.count == 2, "One plan per episode")
        #expect(show.watchPlans.map(\.episodeID) == [2, 1], "Plans stay in time order")
        #expect(show.watchPlan(forEpisode: 1) == moved)
        #expect(moved.id != first.id)
        #expect(moved.code == "S1 E1")
        #expect(moved.episodeName == season[0].name)
    }

    @Test func plansCanBeRescheduledAndRemoved() async throws {
        catalog.setShow(.sample(id: 1, episodes: season))
        let show = await library.track(.sample(id: 1), as: .watching)
        let plan = library.planToWatch(season[2], at: now, for: show)
        let later = now.addingTimeInterval(86_400)

        library.reschedulePlan(plan.id, to: later, for: show)
        #expect(show.watchPlan(forEpisode: 3)?.date == later)
        #expect(show.watchPlan(forEpisode: 3)?.id == plan.id)

        library.removePlan(plan.id, for: show)
        #expect(show.watchPlans.isEmpty)
    }
}
