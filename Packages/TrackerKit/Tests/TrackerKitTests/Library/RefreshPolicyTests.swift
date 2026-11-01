import Foundation
import Testing

@testable import TrackerKit

@Suite("Refresh policy")
struct RefreshPolicyTests {
    private let policy = RefreshPolicy(watchingMaxAge: .seconds(3600), watchedMaxAge: .seconds(36000))
    private let now = Date.iso("2026-11-01T12:00:00Z")

    @Test func defaultsCheckWatchingShowsEverySixHoursAndOthersDaily() {
        let defaults = RefreshPolicy()
        func needsRefresh(hoursAgo: Double, _ status: WatchStatus) -> Bool {
            defaults.needsRefresh(
                lastRefreshedAt: now.addingTimeInterval(-hoursAgo * 3600),
                nextAirstamp: nil,
                status: status,
                now: now
            )
        }

        #expect(!needsRefresh(hoursAgo: 5.9, .watching))
        #expect(needsRefresh(hoursAgo: 6, .watching))
        #expect(!needsRefresh(hoursAgo: 23.9, .watched))
        #expect(needsRefresh(hoursAgo: 24, .watched), "Renewal news arrives within about a day")
        #expect(needsRefresh(hoursAgo: 24, .wantToWatch))
    }

    @Test func neverRefreshedShowNeedsRefresh() {
        #expect(policy.needsRefresh(lastRefreshedAt: nil, nextAirstamp: nil, status: .watched, now: now))
    }

    @Test func freshWatchingShowIsSkipped() {
        let refreshed = now.addingTimeInterval(-1800)
        #expect(!policy.needsRefresh(lastRefreshedAt: refreshed, nextAirstamp: nil, status: .watching, now: now))
    }

    @Test func staleWatchingShowNeedsRefresh() {
        let refreshed = now.addingTimeInterval(-3600)
        #expect(policy.needsRefresh(lastRefreshedAt: refreshed, nextAirstamp: nil, status: .watching, now: now))
    }

    @Test func watchedShowsUseTheLongerMaxAge() {
        let refreshed = now.addingTimeInterval(-7200)
        #expect(!policy.needsRefresh(lastRefreshedAt: refreshed, nextAirstamp: nil, status: .watched, now: now))
    }

    @Test func airedNextEpisodeTriggersRefresh() {
        let refreshed = now.addingTimeInterval(-600)
        let aired = now.addingTimeInterval(-60)
        #expect(policy.needsRefresh(lastRefreshedAt: refreshed, nextAirstamp: aired, status: .watching, now: now))
    }

    @Test func airedEpisodeAlreadyRefreshedAfterAiringIsSkipped() {
        // The catalog may not list the following episode yet; don't refetch on every launch.
        let aired = now.addingTimeInterval(-600)
        let refreshed = now.addingTimeInterval(-60)
        #expect(!policy.needsRefresh(lastRefreshedAt: refreshed, nextAirstamp: aired, status: .watching, now: now))
    }
}
