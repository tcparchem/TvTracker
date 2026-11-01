import Foundation
import Testing

@testable import TrackerKit

@MainActor
@Suite("Show search")
struct ShowSearchTests {
    private let catalog = StubCatalog()
    private let sleeps = SleepRecorder()

    private func makeSearch() -> ShowSearch {
        ShowSearch(catalog: catalog, debounce: .milliseconds(300), sleep: sleeps.sleep)
    }

    @Test func blankQueryStaysIdle() async {
        let search = makeSearch()
        search.query = "   "

        await search.search()

        #expect(search.phase == .idle)
        #expect(sleeps.recorded.isEmpty)
    }

    @Test func searchDebouncesThenShowsResults() async {
        catalog.setShow(.sample(id: 1, name: "Severance"))
        catalog.setShow(.sample(id: 2, name: "Slow Horses"))
        let search = makeSearch()
        search.query = "sever"

        await search.search()

        #expect(sleeps.recorded == [.milliseconds(300)])
        #expect(search.phase == .results([.sample(id: 1, name: "Severance")]))
    }

    @Test func clearingTheQueryReturnsToIdle() async {
        catalog.setShow(.sample(id: 1, name: "Severance"))
        let search = makeSearch()
        search.query = "sever"
        await search.search()

        search.query = ""
        await search.search()

        #expect(search.phase == .idle)
    }

    @Test func failuresAreReportedAndRetryable() async {
        let search = ShowSearch(catalog: FailingCatalog(), sleep: sleeps.sleep)
        search.query = "anything"

        await search.search()
        #expect(search.phase == .failed(.offline))

        await search.retry()
        #expect(search.phase == .failed(.offline))
    }

    @Test func cancelledSearchDoesNotOverwriteResults() async {
        let search = ShowSearch(catalog: catalog, sleep: { _ in throw CancellationError() })
        search.query = "sever"

        await search.search()

        #expect(search.phase == .idle)
    }
}

private struct FailingCatalog: ShowCatalog {
    func searchShows(matching query: String) async throws(CatalogError) -> [ShowDetails] { throw .offline }
    func show(id: Int) async throws(CatalogError) -> ShowDetails { throw .offline }
    func episodes(inSeason seasonID: Int) async throws(CatalogError) -> [GuideEpisode] { throw .offline }
}
