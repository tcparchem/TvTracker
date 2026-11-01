# TV Tracker

A minimal iOS app for keeping track of the shows you're watching across streaming services, and
when each one's next episode comes out.

- **Watching** groups your shows by when the next episode is released: Today, Tomorrow, each day
  of the coming week, Later, and No Upcoming Episodes. Each row shows the platform, episode number
  and local release time.
- **Calendar** shows every episode of the shows you're watching by **month**, **week** or **day**.
  The month grid has a colored dot per episode (by platform). Tap a day to see its episodes; tap a
  day in the week strip to open it in Day view; swipe or use the arrows to change period.
- **Watchlist** keeps shows you want to watch, such as ones friends recommend. In Search, touch and
  hold **+** and choose **Add to Watchlist…** to note who recommended it. Swipe right on a
  watchlist show to start watching it.
- **Watched** lists finished shows and calls out any that have a new episode coming.
- **Search** finds shows by name. Tap **+** to add to Watching, or touch and hold to add to the
  Watchlist or Watched.
- **Episode guide:** every season and episode of a show, including finished multi-season shows,
  with air dates, runtimes and summaries (tap to expand). Opens from a show's page.
- **Show details** link to the show on IMDb and TVmaze, and show the next and last episodes, the weekly slot converted to your time zone,
  and let you override the platform (for example, an FX show you watch on Hulu).

- **Alerts:** by default you get one notification on the day each episode of a show you're
  watching comes out, saying what time it airs in your current time zone (for example "New episode
  today at 9:00 PM on HBO."). The gear button opens Settings: turn alerts off, choose the alert
  time (9:00 AM by default), or switch to an alert at the moment each episode airs. Each show's
  page has its own Alerts switch.
- **New seasons and renewals:** for shows you're watching or have watched, you get an alert when a
  show is renewed (back from "awaiting renewal" or ended), a new season is announced, or a season
  gets a premiere date, plus one on premiere day. It has its own switch in Settings.

Swipe right on a row to move a show between Watching and Watched; swipe left to remove it.

## Privacy

Everything you track is stored only on this device with SwiftData (CloudKit is explicitly
disabled). There's no account, analytics or telemetry. The only network requests are anonymous
reads of public show data and poster images from TVmaze.

## Data source

Show data comes from the [TVmaze API](https://www.tvmaze.com/api). It was chosen because:

- It needs **no API key**, so nothing secret ships in the app.
- Each show lists its network or streaming service (`network` / `webChannel`), its weekly
  schedule, and its next and previous episodes with exact UTC air times.
- It's free for this use. Data is licensed CC BY-SA, and the app credits TVmaze in Search and on
  every show's detail page as required.

Each refresh loads the show, its list of seasons and IMDb ID, and every episode of its current (and
any announced) season, which feeds the calendar and alerts. The episode guide loads other seasons
on demand. Renewals are spotted by comparing a show's seasons and status with the previous refresh. Rate limits (about 20 requests per 10 seconds) are handled with limited concurrency and
backoff that honours `Retry-After`.

**Possible addition:** [TMDB](https://developer.themoviedb.org) offers per-country "where to
watch" providers (from JustWatch), which would help when a show airs on one network but streams
elsewhere. It needs a free API key and its own attribution. The `ShowCatalog` protocol is the
seam for adding it.

## Architecture

```
TvTracker/                  App target: SwiftUI views only
  App/                      Entry point, dependency wiring, tab layout
  Features/                 Watching, Watched, Search, ShowDetail
  Components/               Reusable rows, posters, platform badges
Packages/TrackerKit/        All logic, independent of UI
  Domain/                   Value types: ShowDetails, Episode, Platform, statuses
  Networking/               HTTPClient seam, TVmaze client, DTOs and mapping
  Persistence/              Versioned SwiftData schema, migration plan, container
  Library/                  ShowLibrary (add/update/refresh), RefreshPolicy, SeasonChangeDetector
  Guide/                    EpisodeGuide: seasons loaded on demand and cached
  Notifications/            Alert preferences, pure NotificationPlanner, scheduler over a
                            NotificationCenterClient seam
  Scheduling/               Release-day grouping, month/week/day calendar math, date text
  Search/                   Debounced, cancellation-safe search state
  Samples/                  Offline sample catalog for previews and UI tests (DEBUG only)
TvTrackerUITests/           XCUITest flows plus a screenshot tour
```

- **Swift 6** with strict concurrency. The app target defaults to `@MainActor` isolation.
- **SwiftData** with versioned schemas and a tested migration plan. V2 added season episodes and
  per-show alerts; V3 added seasons, IMDb IDs and recommendations. Migrated shows are refetched so
  the new data loads. Earlier schemas are frozen copies, and `Episode`/`AiringSlot` (stored in
  every version) never change.
- **Observation** (`@Observable`) for `ShowLibrary` and `ShowSearch`, injected through the SwiftUI
  environment; views read persisted data directly with `@Query`.
- **Liquid Glass**: system tab bar with a search tab and minimize-on-scroll, glass and
  glass-prominent button styles.
- Shows refresh when the app becomes active, but only those that are stale. Watching shows are
  refreshed after 6 hours or once their known next episode has aired; watched shows after 3 days.
  Pull to refresh forces an update. A background app refresh task keeps data and alerts current
  between launches.
- **Notifications** are local only. iOS allows 64 pending alerts per app, so the soonest 60 are
  scheduled and the plan is rebuilt whenever shows, settings or the time zone change. Tapping an
  alert opens the show.

## Development

Requires Xcode 27.2 and the iOS 27.2 simulator runtime.

```bash
make test-unit   # TrackerKit unit tests on the Mac (Swift Testing), a few seconds
make test        # Full test plan on the simulator: unit tests + UI tests
make lint        # swift-format, strict
make format
```

UI tests launch the app with `-ui-testing` (in-memory store and the offline sample catalog) and
optionally `-seed-library`, so they're deterministic and never touch the network. Pass the same
arguments in the scheme to try the app with sample data.

The `ScreenshotTour` UI test saves every main screen as an attachment. To review them:

```bash
xcrun xcresulttool export attachments --path <result bundle> --output-path screenshots
```

Before shipping to a device, set your development team in the TvTracker target's Signing settings
and change the bundle identifier (`com.trevor.TvTracker`) if needed.
