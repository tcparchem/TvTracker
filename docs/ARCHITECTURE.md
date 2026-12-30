# Architecture

This document describes the structure of TV Tracker.
Read it before you change the code.
For procedures, refer to [DEVELOPMENT.md](DEVELOPMENT.md).

## Summary

- The app target `TvTracker` contains only SwiftUI views and the object graph.
- The local Swift package `TrackerKit` contains all logic: data model, network client, storage, rules, and text formats.
- `TrackerKit` has no SwiftUI code. Unit tests run on the Mac with `swift test`.
- The app uses Swift 6 strict concurrency. The app target uses `MainActor` as its default actor isolation.
- SwiftData syncs the store through the private CloudKit database of the user. The only other network server is the public TVmaze API.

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
        Net["Networking<br/>ShowCatalog, TVMazeClient,<br/>TMDBClient"]
        Stream["Streaming<br/>WhereToWatch"]
        Store["Persistence<br/>SchemaV1-V6, TrackerStore"]
        Widgets["Widgets<br/>WidgetSnapshot, WidgetStore"]
        Domain["Domain<br/>value types"]
    end
    TVmaze[("TVmaze API")]
    TMDB[("TMDB API")]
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
    Net --> TMDB
    Deps --> Stream
    Stream --> Net
    Store --> Disk
    Disk <-->|"CloudKit sync"| ICloud[("Private iCloud database")]
    Notify --> UN
    BG --> Deps
    Deps --> Widgets
    Ext["TvTrackerWidgets<br/>(widget extension)"] --> Widgets
```

All `TrackerKit` modules use the `Domain` types. The diagram does not show these arrows.

| Folder | Responsibility | Main types |
| --- | --- | --- |
| `TvTracker/App` | Start the app, make the object graph, select tabs, iCloud status | `TvTrackerApp`, `AppDependencies`, `AppRouter`, `RootView`, `ICloudSync` |
| `TvTracker/Features` | One folder for each screen | `WatchingView`, `CalendarView`, `WatchlistView`, `WatchedView`, `SearchView`, `ShowDetailView`, `EpisodeGuideView`, `SettingsView` |
| `TvTracker/Components` | Views that more than one screen uses | `ShowRow`, `PosterView`, `PlatformBadge`, `showStatusActions(for:)` |
| `TvTracker/Intents` | App Intents for Siri, Shortcuts, and Spotlight | `ShowEntity`, `WhatsOnTonightIntent`, `TvTrackerShortcuts` |
| `TvTracker/Features/Developer` | Developer menu and shake detection (`DEBUG` only) | `DeveloperMenuView`, `NetworkTrafficView`, `developerMenuOnShake()` |
| `TrackerKit/Domain` | Value types and protocols | `ShowDetails`, `Episode`, `SeasonSummary`, `GuideEpisode`, `WatchStatus`, `ShowCatalog` |
| `TrackerKit/Networking` | HTTP clients for TVmaze and TMDB, wire types, and the map from wire types to domain types | `TVMazeClient`, `TMDBClient`, `APITransport`, `HTTPClient` |
| `TrackerKit/Streaming` | Where to watch a show, loaded on demand | `WhereToWatch` |
| `TrackerKit/Persistence` | SwiftData schemas, migration, CloudKit configuration | `SchemaV6.TrackedShow`, `TrackerMigrationPlan`, `TrackerStore` |
| `TrackerKit/Library` | All changes to tracked shows, refresh, news, watch history | `ShowLibrary`, `RefreshPolicy`, `SeasonChangeDetector`, `ShowEvent`, `WatchHistory`, `WatchProgress` |
| `TrackerKit/Diagnostics` | In-memory log of HTTP requests for the developer menu | `NetworkLog`, `NetworkRecorder`, `NetworkLogEntry` |
| `TrackerKit/Notifications` | Alert rules, alert text, system center | `EpisodeNotifications`, `NotificationPlanner`, `PreferencesStore`, `NotificationCenterClient` |
| `TrackerKit/Scheduling` | Release days, calendar math, date text | `ReleaseSchedule`, `EpisodeCalendar`, `ReleaseFormatter` |
| `TrackerKit/Planning` | Calendar events for watch plans | `CalendarSync`, `CalendarEventDraft` |
| `TrackerKit/Widgets` | Widget data and the file that the app and the widgets share | `WidgetSnapshot`, `WidgetStore` |
| `TrackerWidgetUI` | SwiftUI widget views, for the extension and the developer menu | `UpNextView`, `UpNextLayout` |
| `TvTrackerWidgets` | Widget extension target | `UpNextWidget`, `UpNextProvider`, `MarkEpisodeWatchedIntent` |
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
        <<SwiftData model, SchemaV6>>
        +Int showID
        +String syncKey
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
        +[WatchPlan] watchPlans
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
    class WatchPlan {
        <<Codable, stored, frozen>>
        id, episodeID, season, number
        episodeName, date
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
    TrackedShow *-- WatchPlan
    ShowDetails ..> TrackedShow : apply()
```

`WatchStatus` has three values. `TrackedShow` stores the raw value as a string.

```mermaid
stateDiagram-v2
    [*] --> wantToWatch: Add to Watchlist
    [*] --> watching: Add to Watching
    [*] --> watched: Add to Watched
    wantToWatch --> watching: Start Watching
    watching --> watched: Watched, or last episode checked off
    watched --> watching: Watching
    watching --> wantToWatch
    watched --> wantToWatch
```

| Status | Tab | Episode alerts | New season alerts | Calendar |
| --- | --- | --- | --- | --- |
| `wantToWatch` | **Watchlist** | No | No | No |
| `watching` | **Watching** | All episodes | Yes | Yes |
| `watched` | **Watched** | Season premieres, and a week before | Yes | No |

## Storage and migration

`TrackerStore.makeContainer(syncsWithICloud: true)` makes the `ModelContainer` with `cloudKitDatabase: .private("iCloud.com.trevor.TvTracker")`.
Tests and the `-ui-testing` mode use `cloudKitDatabase: .none`.
`TrackerMigrationPlan` moves old stores to the current schema.

```mermaid
stateDiagram-v2
    direction LR
    V1: SchemaV1 (frozen)
    V2: SchemaV2 (frozen)<br/>+ episodes, notificationsEnabled
    V3: SchemaV3 (frozen)<br/>+ seasons, imdbID, recommendedBy
    V4: SchemaV4 (frozen)<br/>+ watchedEpisodeIDs
    V5: SchemaV5 (frozen)<br/>CloudKit rules, + syncKey
    V6: SchemaV6 (current)<br/>+ watchPlans
    V1 --> V2: migrateV1toV2<br/>set lastRefreshedAt = nil
    V2 --> V3: migrateV2toV3<br/>set lastRefreshedAt = nil
    V3 --> V4: migrateV3toV4<br/>set lastRefreshedAt = nil<br/>mark watched shows for backfill
    V4 --> V5: migrateV4toV5<br/>remove unique constraint<br/>give each show a syncKey
    V5 --> V6: migrateV5toV6<br/>lightweight
```

- Each migration sets `lastRefreshedAt` to `nil`. The next refresh then loads the new fields.
- `migrateV3toV4` sets `marksAiredEpisodesWatchedOnRefresh` for shows with the status `watched`. The next refresh marks all of their aired episodes as watched.
- A frozen schema keeps only its stored properties. Do not change a frozen schema.

### CloudKit sync

```mermaid
sequenceDiagram
    participant A as Device A
    participant CK as Private iCloud database
    participant B as Device B
    A->>CK: Export change (SwiftData does this)
    CK-->>B: Push notification
    B->>B: Import change
    B->>B: NSPersistentStoreRemoteChange
    B->>B: mergeDuplicates(), setNeedsReschedule()
```

CloudKit sets these rules on `SchemaV5` and all later schemas:

- No unique constraints. Two devices can thus add the same show. `ShowLibrary.mergeDuplicates()` keeps one record for each `showID`.
- Each stored property must be optional or have a default value. `CloudKitCompatibilityTests` makes sure of this.
- After the schema goes to the CloudKit production environment, you can only add properties. You cannot remove or rename them.

`mergeDuplicates()` keeps the record with the earliest `addedAt`, then the lowest `syncKey`. All devices thus keep the same record. The merge joins the watched episodes, keeps the most recent status, and keeps an alert opt-out.

`ICloudSync` reads the account status with `CKContainer.accountStatus()`. Settings shows the status. Without an iCloud account, SwiftData keeps the data on the device.

`ICloudSync` also reads `NSPersistentCloudKitContainer.eventChangedNotification`. `SyncActivity` turns these events into the last sync time, the current state, and the last error. Only a successful import or export changes the last sync time. The app keeps the time in `UserDefaults`.

SwiftData has no API to start a sync. **Sync Now** saves the context, which starts an export, and refreshes all shows from TVmaze. Imports from other devices start with a push notification or when the app becomes active.
- All schema versions store `Episode` and `AiringSlot`. Do not change their fields.

## Episode progress

`TrackedShow.watchedEpisodeIDs` holds the identifiers of the watched episodes. `WatchProgress` calculates all other values from this list and `knownEpisodes`.

- **Order**: Season, then episode number.
- **Next episode** (`nextUp`): The first unwatched episode after the last watched episode. Thus, a skipped episode does not stop progress.
- **Remaining** (`remainingCount`): Aired episodes from `nextUp` that are not watched.
- **Ongoing season** (`ongoingSeason`): A season that has aired episodes and upcoming episodes.
- **Behind** (`behindCount`): The **Watching** tab shows this count. It is `remainingCount`. Before the user watches an episode, it counts only the aired episodes of the ongoing season.
- **Caught up** (`isCaughtUp`): The user watched one or more episodes, and no aired episode remains.
- **Finished** (`isFinished`): The user watched one or more episodes, and no aired or upcoming episode follows them.

Rules in `ShowLibrary`:

- A change to the status `watched` marks all aired episodes as watched.
- If the episode list is not complete yet, `ShowLibrary` sets `marksAiredEpisodesWatchedOnRefresh`. The next refresh then marks the episodes.
- A change from `watched` to a different status does not change the watched episodes.
- `statusChangedAt` is the finish date of a `watched` show. `WatchHistory.sorted(_:by:finishedAt:name:)` orders the **Watched** tab by this date or by name.
- When the user's check marks finish a show with the status `watching`, the status changes to `watched`. Skipped episodes stay unwatched.
- A refresh never does this. Thus, a show that the user moves back to `watching` stays there.
- `comeback(of:)` gives new episodes or an announced season of a finished show. The **Watched** tab shows a button for these shows.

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
- A show with the status `watched` also gets an alert 7 days before a later season starts. Its identifier is `premiere-<showID>-<season>`. A reschedule replaces it. The date comes from the first episode, or from the season if no episode is listed.
- If less than 7 days remain when the app learns the date, there is no week-ahead alert.
- Alerts about a `watched` show have the category `NEW_SEASON`. Its **Watch New Season** action changes the status to `watching`.
- Plan reminders use the identifier `plan-<planID>` and the category `WATCH_PLAN`. This category has the **Mark Watched** action. A reschedule replaces all `episode-` and `plan-` requests. Reminders are for plans of all shows, but not for watched episodes.
- `NotificationDelegate` handles the two actions. For **Mark Watched**, it reads `showID` and `episodeID` from `userInfo` and calls `ShowLibrary.setEpisode(_:watched:for:)`.
- iOS keeps a maximum of 64 scheduled requests for each app. The planner keeps the soonest 60.
- `PreferencesStore` saves `NotificationPreferences` as JSON in `UserDefaults`. The decoder gives default values to keys that are not in the JSON.
- A tap on an alert opens the show. `NotificationDelegate` reads `showID` from `userInfo` and calls `AppRouter.open(_:)`.

## Spoiler protection

`SpoilerPolicy.hidesDetails(of:in:isEnabled:)` decides if the title and summary of an episode are a spoiler. An episode is a spoiler when the user did not watch it and it is not the next episode (`WatchProgress.nextUp`).

- `DisplayPreferences.hidesSpoilers` turns the rule on or off. `PreferencesStore` keeps it on each device. The default is on.
- Views use `EpisodeText.title(code:name:hidesName:)`. A hidden title shows only the episode code.
- `EpisodeNotifications` gives `hiddenEpisodeIDs` to `NotificationPlanner`. Thus, alerts on the Lock Screen do not show spoiler titles.

## Siri, Shortcuts, and Spotlight

The app target defines App Intents in `TvTracker/Intents`:

| Intent | Result |
| --- | --- |
| `WhatsOnTonightIntent` | Today's new episodes and plans that the user did not watch |
| `NextEpisodeIntent` | The next episode of a show, or when it comes out |
| `MarkNextEpisodeWatchedIntent` | Marks the next episode as watched |
| `OpenShowIntent` | Opens the show page, for example from Spotlight |

- `ShowEntity` is an `AppEntity` and an `IndexedEntity`. `ShowEntityQuery` finds shows by name.
- `TvTrackerShortcuts` gives the Siri phrases. They operate without setup.
- `AppDependencyManager` gives `ShowLibrary`, `PreferencesStore`, and `AppRouter` to the intents.
- `IntentAnswers` in TrackerKit makes all of the answer text. Thus, unit tests can examine the text.
- Each time the app becomes active, `ShowIndexing` updates Spotlight and the show names for Siri.

## Where to watch

`TMDBClient` is a `WatchProviderCatalog`. It finds a show by its IMDb identifier with `/find/{imdb_id}`, then reads `/tv/{id}/watch/providers`. TMDB gets these data from JustWatch.

- The token comes from the build setting `TMDB_READ_ACCESS_TOKEN` in `Config/Secrets.xcconfig`, which git ignores. `Info.plist` copies it into the key `TMDBReadAccessToken`.
- If there is no token, `AppDependencies.whereToWatch` is `nil` and the show page does not show the section.
- `WhereToWatch` keeps the results in memory for 6 hours. It does not store them, because offers change frequently.
- The region is the region of the device locale. If the locale has no country, the region is `US`.
- `APITransport` sends the requests for `TVMazeClient` and `TMDBClient`. It retries rate-limited requests.
- `NetworkLog` replaces the `Authorization` header with `<redacted>`. Thus, the developer menu does not show the token.
- In UI tests, `SampleWatchProviders` gives made-up offers.

## Widgets

The widget extension does not open the SwiftData store. Two processes that use one CloudKit store can cause sync errors. The app and the extension share files in the App Group container `group.com.trevor.TvTracker` through `WidgetStore`:

- `widget-snapshot.json` holds a `WidgetSnapshot`: the episodes and plans of the next 7 days that the user did not watch, with a maximum of 12 items. Only the app writes it.
- `widget-commands.json` holds a queue of `WidgetStore.Command` values. The extension adds a command when the user taps a check mark. It also removes the episode from the snapshot immediately.

```mermaid
sequenceDiagram
    participant App as App (WidgetRefresher)
    participant Files as App Group files
    participant Ext as Widget extension
    App->>Files: write(snapshot)
    App->>Ext: WidgetCenter.reloadAllTimelines()
    Ext->>Files: readSnapshot()
    Note over Ext: User taps the check mark
    Ext->>Files: markWatched(showID:episodeID:)
    Note over App: App becomes active
    App->>Files: takeCommands()
    App->>App: ShowLibrary.setEpisode(_:watched:for:)
```

- `WidgetRefresher` writes the snapshot 0.5 seconds after each library change, and each time the app becomes active.
- The timeline has one entry for each day of the snapshot. `WidgetSnapshot.items(at:calendar:)` removes the items of earlier days.
- The URL `tvtracker://show/<showID>` opens a show page. `RootView` handles it in `onOpenURL`.
- `WidgetStore` uses `NSFileCoordinator`. Thus, the two processes do not write a file at the same time.

## Watch plans

A `WatchPlan` is the time when the user plans to watch an episode. `TrackedShow.watchPlans` holds the plans of a show, with a maximum of one plan for each episode.

- `ShowLibrary.planToWatch(_:at:for:)` adds a plan. If the episode has a plan, the new plan replaces it.
- A plan keeps a copy of the season, number, and title of the episode. Thus, it shows correctly if the episode list is not loaded.
- Any view can open the planner sheet through the `\.planEpisode` environment action. `RootView` installs the sheet with `.watchPlanner()`.

`PlanCalendarExporter` copies plans into a "TV Tracker" calendar with EventKit. The user turns it on in Settings. It must have full calendar access, because EventKit cannot change or delete events with write-only access.

- `CalendarSync.drafts(for:in:)` makes one event for each plan from 30 days ago to 2 years ahead. The event URL is `tvtracker://plan/<planID>`.
- `CalendarSync.actions(desired:existing:)` compares the events with the plans. It creates, updates, and deletes events. It removes duplicate events that two devices made for one plan. It does not change events that the user made.
- The exporter syncs after each library change, each preference change, each remote change, and each time the app becomes active.
- When the user turns the export off, the exporter removes the plan events. It keeps the calendar.

`EpisodeCalendar.entries(...)` combines releases and plans into `CalendarEntry` values for each day. The `kinds` parameter selects releases, plans, or both. Releases come only from shows with the status `watching`. Plans come from all shows.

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
| SwiftData with CloudKit | <https://developer.apple.com/documentation/swiftdata/syncing-model-data-across-a-persons-devices> |
| CloudKit | <https://developer.apple.com/documentation/cloudkit> |
| CloudKit Console | <https://icloud.developer.apple.com> |
| `VersionedSchema` | <https://developer.apple.com/documentation/swiftdata/versionedschema> |
| `SchemaMigrationPlan` | <https://developer.apple.com/documentation/swiftdata/schemamigrationplan> |
| `@Query` | <https://developer.apple.com/documentation/swiftdata/query> |
| Observation | <https://developer.apple.com/documentation/observation> |
| User Notifications | <https://developer.apple.com/documentation/usernotifications> |
| `UNCalendarNotificationTrigger` | <https://developer.apple.com/documentation/usernotifications/uncalendarnotificationtrigger> |
| Notification permission | <https://developer.apple.com/documentation/usernotifications/asking-permission-to-use-notifications> |
| Background Tasks | <https://developer.apple.com/documentation/backgroundtasks> |
| App Intents | <https://developer.apple.com/documentation/appintents> |
| WidgetKit | <https://developer.apple.com/documentation/widgetkit> |
| Interactive widgets | <https://developer.apple.com/documentation/widgetkit/adding-interactivity-to-widgets-and-live-activities> |
| App Groups | <https://developer.apple.com/documentation/xcode/configuring-app-groups> |
| EventKit | <https://developer.apple.com/documentation/eventkit> |
| SwiftUI `backgroundTask` | <https://developer.apple.com/documentation/swiftui/scene/backgroundtask(_:action:)> |
| Swift Testing | <https://developer.apple.com/documentation/testing> |
| UI tests (XCUIAutomation) | <https://developer.apple.com/documentation/xcuiautomation> |
| Privacy manifest | <https://developer.apple.com/documentation/bundleresources/privacy-manifest-files> |
| Swift concurrency | <https://docs.swift.org/swift-book/documentation/the-swift-programming-language/concurrency/> |
| swift-format | <https://github.com/swiftlang/swift-format> |
| TVmaze API | <https://www.tvmaze.com/api> |
| TMDB API | <https://developer.themoviedb.org/docs/getting-started> |
| TMDB watch providers | <https://developer.themoviedb.org/reference/tv-series-watch-providers> |
| TMDB find by IMDb ID | <https://developer.themoviedb.org/reference/find-by-id> |
| Xcode build configuration files | <https://developer.apple.com/documentation/xcode/adding-a-build-configuration-file-to-your-project> |
