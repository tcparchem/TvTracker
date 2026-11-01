# Architecture

This document describes the structure of TV Tracker.
Read it before you change the code.
For procedures, refer to [DEVELOPMENT.md](DEVELOPMENT.md).

## Summary

- The app target `TvTracker` contains only SwiftUI views and the object graph.
- The local Swift package `TrackerKit` contains all logic: data model, network client, storage, rules, and text formats.
- `TrackerKit` has no SwiftUI code. Unit tests run on the Mac with `swift test`.
- The app uses Swift 6 strict concurrency. The app target uses `MainActor` as its default actor isolation.
- Data stays on the device. The only network server is the public TVmaze API.

## Modules

```mermaid
flowchart TB
    subgraph App["TvTracker (app target)"]
        Views["Features/*<br/>SwiftUI views"]
        Deps["AppDependencies<br/>object graph"]
        Router["AppRouter<br/>tab and path"]
        BG["BackgroundRefresh"]
    end
    subgraph Kit["TrackerKit (Swift package)"]
        Library["Library<br/>ShowLibrary, RefreshPolicy,<br/>SeasonChangeDetector"]
        Notify["Notifications<br/>EpisodeNotifications,<br/>NotificationPlanner"]
        Guide["Guide<br/>EpisodeGuide"]
        Search["Search<br/>ShowSearch"]
        Sched["Scheduling<br/>ReleaseSchedule, EpisodeCalendar,<br/>ReleaseFormatter"]
        Net["Networking<br/>ShowCatalog, TVMazeClient"]
        Store["Persistence<br/>SchemaV1-V3, TrackerStore"]
        Domain["Domain<br/>value types"]
    end
    TVmaze[("TVmaze API")]
    Disk[("SwiftData store")]
    UN[["UNUserNotificationCenter"]]

    Views --> Deps
    Views --> Router
    Deps --> Library & Notify & Search
    Views --> Guide & Sched
    Library --> Net & Store
    Notify --> Store
    Guide --> Net
    Search --> Net
    Net --> TVmaze
    Store --> Disk
    Notify --> UN
    BG --> Deps
```

All `TrackerKit` modules use the `Domain` types. The diagram does not show these arrows.

| Folder | Responsibility | Main types |
| --- | --- | --- |
| `TvTracker/App` | Start the app, make the object graph, select tabs | `TvTrackerApp`, `AppDependencies`, `AppRouter`, `RootView` |
| `TvTracker/Features` | One folder for each screen | `WatchingView`, `CalendarView`, `WatchlistView`, `WatchedView`, `SearchView`, `ShowDetailView`, `EpisodeGuideView`, `SettingsView` |
| `TvTracker/Components` | Views that more than one screen uses | `ShowRow`, `PosterView`, `PlatformBadge`, `showStatusActions(for:)` |
| `TvTracker/Features/Developer` | Developer menu and shake detection (`DEBUG` only) | `DeveloperMenuView`, `NetworkTrafficView`, `developerMenuOnShake()` |
| `TrackerKit/Domain` | Value types and protocols | `ShowDetails`, `Episode`, `SeasonSummary`, `GuideEpisode`, `WatchStatus`, `ShowCatalog` |
| `TrackerKit/Networking` | TVmaze HTTP client, wire types, and the map from wire types to domain types | `TVMazeClient`, `HTTPClient`, `TVMaze*` DTOs |
| `TrackerKit/Persistence` | SwiftData schemas and migration | `SchemaV3.TrackedShow`, `TrackerMigrationPlan`, `TrackerStore` |
| `TrackerKit/Library` | All changes to tracked shows, refresh, news, watch history | `ShowLibrary`, `RefreshPolicy`, `SeasonChangeDetector`, `ShowEvent`, `WatchHistory`, `WatchProgress` |
| `TrackerKit/Diagnostics` | In-memory log of HTTP requests for the developer menu | `NetworkLog`, `NetworkRecorder`, `NetworkLogEntry` |
| `TrackerKit/Notifications` | Alert rules, alert text, system center | `EpisodeNotifications`, `NotificationPlanner`, `PreferencesStore`, `NotificationCenterClient` |
| `TrackerKit/Scheduling` | Release days, calendar math, date text | `ReleaseSchedule`, `EpisodeCalendar`, `ReleaseFormatter` |
| `TrackerKit/Guide` | Episode guide state | `EpisodeGuide` |
| `TrackerKit/Search` | Search state with debounce | `ShowSearch` |
| `TrackerKit/Samples` | Offline data for previews and UI tests (`DEBUG` only) | `SampleCatalog`, `InMemoryNotificationCenter` |

## Object graph

`AppDependencies` makes each object one time and puts it in the SwiftUI environment.
Views read objects with `@Environment` and read stored shows with `@Query`.

```mermaid
flowchart LR
    Container["ModelContainer"] --> Library["ShowLibrary"]
    Catalog["ShowCatalog<br/>(TVMazeClient)"] --> Library
    Catalog --> Search["ShowSearch"]
    Catalog -->|"environment"| GuideView["EpisodeGuideView"]
    Prefs["PreferencesStore"] --> Notifs["EpisodeNotifications"]
    Container --> Notifs
    Center["NotificationCenterClient"] --> Notifs
    Library -->|"onChange"| Notifs
    Library -->|"onShowEvents"| Notifs
    Prefs -->|"onChange"| Notifs
```

In debug builds, `NetworkRecorder` wraps `URLSession.shared` before `TVMazeClient` uses it. The recorder adds each request to `NetworkLog`. Release builds give `URLSession.shared` directly to `TVMazeClient`.

With the `-ui-testing` launch argument, `AppDependencies.makeSample(seeded:)` gives an in-memory store, `SampleCatalog`, and `InMemoryNotificationCenter`.
The UI tests use this mode. They do not use the network or show the system permission alert.

## Data flow: refresh

The app refreshes stale shows when it becomes active and in background app refresh.
Pull to refresh does a refresh of all shows.

```mermaid
sequenceDiagram
    participant Root as RootView
    participant Lib as ShowLibrary
    participant Pol as RefreshPolicy
    participant API as TVMazeClient
    participant Det as SeasonChangeDetector
    participant N as EpisodeNotifications

    Root->>Lib: refreshShows()
    Lib->>Pol: needsRefresh(show)?
    loop each stale show (max 4 at the same time)
        Lib->>API: show(id:)
        API->>API: GET /shows/{id}?embed[]=nextepisode,previousepisode,seasons
        API->>API: GET /shows/{id}/episodes (all episodes)
        API-->>Lib: ShowDetails
        Lib->>Det: events(old snapshot, new details)
        Lib->>Lib: TrackedShow.apply(details)
    end
    Lib->>Lib: modelContext.save()
    Lib-->>N: onChange → setNeedsReschedule()
    Lib-->>N: onShowEvents → deliver(events)
```

Rules:

- `RefreshPolicy` refreshes a show with the status `watching` after 6 hours. It refreshes other shows after 1 day. Thus, a renewal alert arrives approximately 1 day after TVmaze updates the show. It also refreshes a show after its known next episode airs.
- `TVMazeClient` tries again after HTTP 429 with exponential backoff. It obeys the `Retry-After` header.
- `TVMazeClient` maps all failures to `CatalogError`.
- `TVMazeClient` gets all episodes of a show in one request. If the season list shows more than 500 episodes, it gets only the current and announced seasons. A season with no episode count counts as 25 episodes.
- A show that has no `lastRefreshedAt` has no baseline. `SeasonChangeDetector` sends no events for it.

## Data model

```mermaid
classDiagram
    class TrackedShow {
        <<SwiftData model, SchemaV4>>
        +Int showID unique
        +String name
        +WatchStatus watchStatus
        +String? platformName
        +String? customPlatformName
        +RunStatus runStatus
        +Episode? nextEpisode
        +Episode? previousEpisode
        +[Episode] episodes
        +[SeasonSummary] seasons
        +String? imdbID
        +String? recommendedBy
        +[Int] watchedEpisodeIDs
        +Bool marksAiredEpisodesWatchedOnRefresh
        +Bool notificationsEnabled
        +Date? lastRefreshedAt
        +apply(ShowDetails)
        +knownEpisodes [Episode]
    }
    class Episode {
        <<Codable, stored, frozen>>
        id, name, season, number
        airstamp, airdate, hasAirtime
    }
    class AiringSlot {
        <<Codable, stored, frozen>>
        weekdays, time, timeZoneIdentifier
    }
    class SeasonSummary {
        <<Codable, stored>>
        id, number, name, episodeCount
        premiereDate, endDate
    }
    class ShowDetails {
        <<value from ShowCatalog>>
    }
    class GuideEpisode {
        <<value, not stored>>
    }
    TrackedShow *-- Episode
    TrackedShow *-- AiringSlot
    TrackedShow *-- SeasonSummary
    ShowDetails ..> TrackedShow : apply()
```

`WatchStatus` has three values. `TrackedShow` stores the raw value as a string.

```mermaid
stateDiagram-v2
    [*] --> wantToWatch: Add to Watchlist
    [*] --> watching: Add to Watching
    [*] --> watched: Add to Watched
    wantToWatch --> watching: Start Watching
    watching --> watched: Watched
    watched --> watching: Watching
    watching --> wantToWatch
    watched --> wantToWatch
```

| Status | Tab | Episode alerts | New season alerts | Calendar |
| --- | --- | --- | --- | --- |
| `wantToWatch` | **Watchlist** | No | No | No |
| `watching` | **Watching** | All episodes | Yes | Yes |
| `watched` | **Watched** | Season premieres only | Yes | No |

## Storage and migration

`TrackerStore.makeContainer()` makes the `ModelContainer` with `cloudKitDatabase: .none`.
`TrackerMigrationPlan` moves old stores to the current schema.

```mermaid
stateDiagram-v2
    direction LR
    V1: SchemaV1 (frozen)
    V2: SchemaV2 (frozen)<br/>+ episodes, notificationsEnabled
    V3: SchemaV3 (frozen)<br/>+ seasons, imdbID, recommendedBy
    V4: SchemaV4 (current)<br/>+ watchedEpisodeIDs
    V1 --> V2: migrateV1toV2<br/>set lastRefreshedAt = nil
    V2 --> V3: migrateV2toV3<br/>set lastRefreshedAt = nil
    V3 --> V4: migrateV3toV4<br/>set lastRefreshedAt = nil<br/>mark watched shows for backfill
```

- Each migration sets `lastRefreshedAt` to `nil`. The next refresh then loads the new fields.
- `migrateV3toV4` sets `marksAiredEpisodesWatchedOnRefresh` for shows with the status `watched`. The next refresh marks all of their aired episodes as watched.
- A frozen schema keeps only its stored properties. Do not change a frozen schema.
- All schema versions store `Episode` and `AiringSlot`. Do not change their fields.

## Episode progress

`TrackedShow.watchedEpisodeIDs` holds the identifiers of the watched episodes. `WatchProgress` calculates all other values from this list and `knownEpisodes`.

- **Order**: Season, then episode number.
- **Next episode** (`nextUp`): The first unwatched episode after the last watched episode. Thus, a skipped episode does not stop progress.
- **Remaining** (`remainingCount`): Aired episodes from `nextUp` that are not watched.
- **Caught up** (`isCaughtUp`): The user watched one or more episodes, and no aired episode remains.

Rules in `ShowLibrary`:

- A change to the status `watched` marks all aired episodes as watched.
- If the episode list is not complete yet, `ShowLibrary` sets `marksAiredEpisodesWatchedOnRefresh`. The next refresh then marks the episodes.
- A change from `watched` to a different status does not change the watched episodes.

## Notifications

`EpisodeNotifications` owns all alerts. It uses `NotificationPlanner` for the rules and the text.
`NotificationPlanner` is a pure value type, so unit tests can examine each rule.

```mermaid
flowchart TD
    Change["Library, preferences,<br/>or time zone change"] --> Debounce["setNeedsReschedule()<br/>500 ms debounce"]
    Debounce --> Resched["reschedule()"]
    Resched --> Auth{"Permission<br/>authorized?"}
    Auth -->|No| Clear["Remove pending<br/>episode-* requests"]
    Auth -->|Yes| Sources["Make NotificationSource<br/>for each show with alerts on"]
    Sources --> Plan["NotificationPlanner.plan()<br/>soonest 60 alerts"]
    Plan --> Replace["Remove pending episode-*<br/>then add new requests"]
    Events["ShowEvent from refresh"] --> Deliver["deliver(events)"]
    Deliver --> Immediate["Add season-* request<br/>with no trigger (now)"]
```

- Episode alerts use the identifier `episode-<episodeID>` and a `UNCalendarNotificationTrigger`. The trigger uses wall-clock components, so the alert follows the device into a new time zone.
- News alerts use `season-<showID>-...` identifiers. A reschedule does not remove them.
- iOS keeps a maximum of 64 scheduled requests for each app. The planner keeps the soonest 60.
- `PreferencesStore` saves `NotificationPreferences` as JSON in `UserDefaults`. The decoder gives default values to keys that are not in the JSON.
- A tap on an alert opens the show. `NotificationDelegate` reads `showID` from `userInfo` and calls `AppRouter.open(_:)`.

## Calendar and dates

- `Episode.releaseDay(in:)` gives the local release day. If an episode has no air time, the app uses its published `airdate`. Thus, the release has the same date in all time zones.
- `ReleaseSchedule` puts shows into `ReleaseWindow` groups for the **Watching** tab.
- `EpisodeCalendar` makes the month grid and the week and day ranges. It uses the first weekday of the locale.
- `ReleaseFormatter` makes all user-visible date and time text.

## Official documentation

| Topic | Link |
| --- | --- |
| SwiftUI | <https://developer.apple.com/documentation/swiftui> |
| Search tab | <https://developer.apple.com/documentation/swiftui/tabrole/search> |
| Tab bar minimize on scroll | <https://developer.apple.com/documentation/swiftui/view/tabbarminimizebehavior(_:)> |
| Liquid Glass | <https://developer.apple.com/documentation/swiftui/applying-liquid-glass-to-custom-views> |
| Glass button style | <https://developer.apple.com/documentation/swiftui/primitivebuttonstyle/glass> |
| SwiftData | <https://developer.apple.com/documentation/swiftdata> |
| `VersionedSchema` | <https://developer.apple.com/documentation/swiftdata/versionedschema> |
| `SchemaMigrationPlan` | <https://developer.apple.com/documentation/swiftdata/schemamigrationplan> |
| `@Query` | <https://developer.apple.com/documentation/swiftdata/query> |
| Observation | <https://developer.apple.com/documentation/observation> |
| User Notifications | <https://developer.apple.com/documentation/usernotifications> |
| `UNCalendarNotificationTrigger` | <https://developer.apple.com/documentation/usernotifications/uncalendarnotificationtrigger> |
| Notification permission | <https://developer.apple.com/documentation/usernotifications/asking-permission-to-use-notifications> |
| Background Tasks | <https://developer.apple.com/documentation/backgroundtasks> |
| SwiftUI `backgroundTask` | <https://developer.apple.com/documentation/swiftui/scene/backgroundtask(_:action:)> |
| Swift Testing | <https://developer.apple.com/documentation/testing> |
| UI tests (XCUIAutomation) | <https://developer.apple.com/documentation/xcuiautomation> |
| Privacy manifest | <https://developer.apple.com/documentation/bundleresources/privacy-manifest-files> |
| Swift concurrency | <https://docs.swift.org/swift-book/documentation/the-swift-programming-language/concurrency/> |
| swift-format | <https://github.com/swiftlang/swift-format> |
| TVmaze API | <https://www.tvmaze.com/api> |
