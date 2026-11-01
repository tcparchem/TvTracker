# TV Tracker

A minimal iOS app for keeping track of the shows you're watching across streaming services, and
when each one's next episode comes out.

- **Watching** groups your shows by when the next episode is released: Today, Tomorrow, each day
  of the coming week, Later, and No Upcoming Episodes. Each row shows the platform, episode number
  and local release time.
- **Watched** lists finished shows and calls out any that have a new episode coming.
- **Search** finds shows by name. Tap **+** to add to Watching, or touch and hold to add to Watched.
- **Show details** show the next and last episodes, the weekly slot converted to your time zone,
  and let you override the platform (for example, an FX show you watch on Hulu).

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

Rate limits (about 20 requests per 10 seconds) are handled with limited concurrency and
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
  Library/                  ShowLibrary (add/update/refresh), RefreshPolicy
  Scheduling/               Release-day grouping, time-zone conversion, date text
  Search/                   Debounced, cancellation-safe search state
  Samples/                  Offline sample catalog for previews and UI tests (DEBUG only)
TvTrackerUITests/           XCUITest flows plus a screenshot tour
```

- **Swift 6** with strict concurrency. The app target defaults to `@MainActor` isolation.
- **SwiftData** with a `VersionedSchema` and `SchemaMigrationPlan` from day one, so later model
  changes can migrate users' data safely.
- **Observation** (`@Observable`) for `ShowLibrary` and `ShowSearch`, injected through the SwiftUI
  environment; views read persisted data directly with `@Query`.
- **Liquid Glass**: system tab bar with a search tab and minimize-on-scroll, glass and
  glass-prominent button styles.
- Shows refresh when the app becomes active, but only those that are stale. Watching shows are
  refreshed after 6 hours or once their known next episode has aired; watched shows after 3 days.
  Pull to refresh forces an update.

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
