# TV Tracker

TV Tracker is a small app for iPhone, iPad, and Mac for the TV shows that you watch.
It shows the platform of each show and the date and time of the next episode.
It syncs your data through your private iCloud account.

<p align="center">
  <picture><source media="(prefers-color-scheme: dark)" srcset="docs/media/hero-dark.jpg"><img src="docs/media/hero-light.jpg" alt="TV Tracker on iPhone: the Watching list, the calendar, and a show page" width="100%"></picture>
</p>

## Highlights

<p align="center">
  <picture><source media="(prefers-color-scheme: dark)" srcset="docs/media/01-watching-dark.jpg"><img src="docs/media/01-watching-light.jpg" alt="Watching: your shows, sorted by the next episode" width="32%"></picture>
  <picture><source media="(prefers-color-scheme: dark)" srcset="docs/media/02-calendar-dark.jpg"><img src="docs/media/02-calendar-light.jpg" alt="Calendar: each release by month, week, or day" width="32%"></picture>
  <picture><source media="(prefers-color-scheme: dark)" srcset="docs/media/03-progress-dark.jpg"><img src="docs/media/03-progress-light.jpg" alt="Show page: mark the next episode watched" width="32%"></picture>
</p>

<p align="center">
  <picture><source media="(prefers-color-scheme: dark)" srcset="docs/media/04-plans-dark.jpg"><img src="docs/media/04-plans-light.jpg" alt="Watch plans in the week view of the calendar" width="32%"></picture>
  <picture><source media="(prefers-color-scheme: dark)" srcset="docs/media/05-where-to-watch-dark.jpg"><img src="docs/media/05-where-to-watch-light.jpg" alt="Where to Watch: streaming services in your country" width="32%"></picture>
  <picture><source media="(prefers-color-scheme: dark)" srcset="docs/media/06-no-spoilers-dark.jpg"><img src="docs/media/06-no-spoilers-light.jpg" alt="Episode guide with hidden spoilers" width="32%"></picture>
</p>

<p align="center">
  <picture><source media="(prefers-color-scheme: dark)" srcset="docs/media/07-widgets-dark.jpg"><img src="docs/media/07-widgets-light.jpg" alt="Up Next widgets for the Home Screen and the Lock Screen" width="32%"></picture>
  <picture><source media="(prefers-color-scheme: dark)" srcset="docs/media/08-search-dark.jpg"><img src="docs/media/08-search-light.jpg" alt="Search for a show" width="32%"></picture>
  <picture><source media="(prefers-color-scheme: dark)" srcset="docs/media/09-privacy-dark.jpg"><img src="docs/media/09-privacy-light.jpg" alt="Privacy: your data stays in your own iCloud account" width="32%"></picture>
</p>

The images show sample data. To make them again, refer to [Make the product images](docs/DEVELOPMENT.md#make-the-product-images).

## Features

- **Watching**: Shows that you watch now. The app puts each show in a group for the release day of its next episode. The groups are **Today**, **Tomorrow**, each day of this week, **Later**, and **No Upcoming Episodes**.
- **Calendar**: New episodes of the shows that you watch, and your plans to watch episodes, in a month view, a week view, or a day view. On the month grid, a dot is a new episode and a ring is a plan. The color shows the platform. Use the **Releases** and **My Plans** buttons to show one or both.
- **Watch plans**: Choose a date and time to watch an episode of any show, old or new. Tap **+** on the calendar, or tap **Plan to Watch** on the show page. Touch and hold an episode in the calendar or the episode guide to plan it. Tap a plan on the calendar to move it or remove it. At the planned time, you get a reminder. Touch and hold the reminder, then tap **Mark Watched** to mark the episode as watched.
- **Watchlist**: Shows that you want to watch later, for example shows that a friend recommends. You can record the name of the friend.
- **Watched**: Shows that you finished. The app tells you when a finished show has a new episode. A show with new episodes or an announced season has a play button. Tap it to move the show to **Watching**. Each row shows the date that you finished the show. The newest is first. Use the sort and filter button to sort by name, or to see one year only.
- **Search**: Find a show by its name. Tap **+** to add the show to **Watching**. Tap **✓** to add a show that you finished: the app marks all of its episodes as watched. Touch and hold **+** to add the show to the **Watchlist**.
- **Show page**: The next episode, the last episode, and the weekly time slot in your time zone. The page also has links to IMDb and TVmaze, and a platform that you can change.
- **Where to Watch**: The show page shows the streaming services that have the show in your country, and the stores that sell it. Touch and hold a service, then tap **Watch on** to make it the platform of the show. This feature operates only with a TMDB token. Refer to [Add the TMDB token](#add-the-tmdb-token).
- **Episode guide**: All seasons and episodes of a show, with dates, runtimes, and summaries. This includes shows that have ended. Tap the circle on an episode to mark it as watched.
- **Apple Calendar**: Turn on **Add Plans to Calendar** in Settings to put your watch plans in a "TV Tracker" calendar in the Calendar app. The app keeps the events up to date when you add, move, or remove plans. The app reads only its own calendar.
- **Widgets**: The **Up Next** widget shows the new episodes and plans of the next 7 days. Add it to the Home Screen (small or medium) or to the Lock Screen. Tap the check mark on a released episode to mark it as watched. The app does not open.
- **Siri and Shortcuts**: Say "What's on tonight in TV Tracker", "What's next in Severance on TV Tracker", or "Mark Severance watched in TV Tracker". The same actions are in the Shortcuts app. Your shows also appear in Spotlight search.
- **Spoiler protection**: The app hides the titles and summaries of episodes after your next episode, until you watch them. This applies to the episode guide, the calendar, the show page, the planner, and notifications. Tap a hidden episode in the episode guide to show it. To turn this off, use **Hide Spoilers** in Settings.
- **Episode progress**: The show page shows the next episode to watch and how many episodes you watched. Tap **Mark S2 E4 Watched** to go to the next episode. For a finished show that you started, the **Watching** tab shows "Up next S2 E4". For a show that you are behind on, it also shows the count, for example "2 behind". Before you mark an episode, the count includes only the season that comes out now.
- **Episode alerts**: One notification on the day of each new episode of a show that you watch. The notification gives the release time in your current time zone.
- **New season alerts**: A notification when a show that you watch or watched gets a renewal, a new season, or a premiere date. You also get a notification on the day of the premiere. For a show that you watched, you also get one a week before the premiere.
- **Watch New Season**: Touch and hold an alert about a show that you watched, then tap **Watch New Season**. The show moves to **Watching**. You can also tap the alert, then tap the button on the show page.
- **Settings**: Tap the gear button to turn alerts on or off and to change the alert time. Settings also shows the iCloud status, the time of the last sync, and a **Sync Now** button.

When you mark the last episode of a show as watched, the app moves the show from **Watching** to **Watched**.
This occurs only if TVmaze lists no more episodes. A show that is already finished in **Watching** has a check mark button. Tap it to move the show.

To mark the next episode as watched, touch and hold the show in a list. Then select **Mark S2 E4 Watched**.
To mark all episodes as watched and move the show to **Watched**, select **Mark Show as Watched**.
The same menu moves a show to a different list or removes it.
You can also swipe right on a row to move the show, or swipe left to remove it.

## Set your place in a show

Use one of these methods:

- On the show page, tap **Mark S2 E4 Watched** after each episode.
- In the episode guide, tap the circle on each episode that you watched.
- In the episode guide, touch and hold an episode. Then select **Mark Watched Up to Here**. This marks the episode and all episodes before it.
- In the episode guide, use the checklist button to mark a full season or all episodes.

The next episode is the first episode that you did not watch after the last episode that you watched.

## Developer menu

Debug builds have a developer menu. Release builds do not have it.

1. Shake the device. In the simulator, select **Device > Shake** (⌃⌘Z).
2. Alternatively, open **Settings** and select **Developer Menu**.
3. Select **Network Traffic** to see each request to TVmaze, with its status, time, headers, and body.
4. Select a request, then tap the copy button to copy it as a `curl` command.

The log stays in memory only. The app deletes it when the app stops. The log does not include poster images.

## Privacy and iCloud sync

TV Tracker stores your shows with SwiftData and syncs them through the private database of your iCloud account.
Only you can read this data. The developer cannot read it.
If you turn on Advanced Data Protection, iCloud encrypts the data end to end.

- Your shows, watched episodes, plans, watchlist, and notes sync to all of your devices.
- **Sync Now** in Settings sends your changes to iCloud and refreshes your shows from TVmaze. Changes from your other devices arrive automatically.
- If you delete the app, your data stays in iCloud. When you install the app again, your data comes back.
- Alert settings stay on each device.
- The widgets read a copy of your next episodes and plans from a file on the device. This file does not sync.
- If you are not signed in to iCloud, the app keeps your data on the device. It starts to sync when you sign in.
- To delete the data from iCloud, open the Settings app and go to **[your name] > iCloud > Manage Storage**.

The app has no account, no analytics, and no telemetry.
The app also sends anonymous requests for public show data and posters to TVmaze.
If you add a TMDB token, the show page sends the IMDb identifier of the show and your country code to TMDB. These requests do not identify you.

## Data source

The show data comes from the [TVmaze API](https://www.tvmaze.com/api).
This API does not use an API key.
The TVmaze data has the [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/) license.
The app shows credit to TVmaze in Search, in Settings, and on each show page.

The **Where to Watch** data comes from [JustWatch](https://www.justwatch.com) through the [TMDB API](https://developer.themoviedb.org).
This product uses the TMDB API but is not endorsed or certified by TMDB.
The app shows credit to TMDB and JustWatch in Settings and on each show page.

## Requirements

- macOS with Xcode 27.2 or later
- The iOS 27.3 simulator runtime
- A device or simulator with iOS 27.2 or later, or a Mac with macOS 27.2 or later

## Build and run

1. Open `TvTracker.xcodeproj` in Xcode.
2. Select the `TvTracker` scheme.
3. Select a simulator, for example iPhone 18 Pro or iPad Pro 13-inch. To run the app on your Mac, select **My Mac (Mac Catalyst)**.
4. Push **Run** (⌘R).

To run the app on an iPhone, do these steps first:

1. Make sure that you are a member of the Apple Developer Program. iCloud sync does not operate with a free Personal Team.
2. Select the `TvTracker` target.
3. In **Signing & Capabilities**, select your development team.
4. If you change the bundle identifier `com.trevor.TvTracker`, also change the iCloud container `iCloud.com.trevor.TvTracker`. Change it in `TvTracker.entitlements` and in `TrackerStore.iCloudContainerIdentifier`.

To test sync, sign in to iCloud on the device or simulator. Then add a show on one device and look for it on a different device.

### Add the TMDB token

The **Where to Watch** section operates only with a TMDB token. Without the token, the app does not show the section.

1. Make a free account on [TMDB](https://www.themoviedb.org/signup).
2. Go to [API settings](https://www.themoviedb.org/settings/api) and copy the **API Read Access Token**.
3. Copy the example file:

   ```bash
   cp Config/Secrets.example.xcconfig Config/Secrets.xcconfig
   ```

4. In `Config/Secrets.xcconfig`, replace `your-token` with your token.
5. Build the app again.

Git ignores `Config/Secrets.xcconfig`. Do not commit your token.

### Sample data

To see the app with sample data and no network, add these launch arguments to the scheme:

```text
-ui-testing -seed-library
```

## Test

Use the `Makefile` targets.
They use the Xcode toolchain, also when `xcode-select` points to the Command Line Tools.

| Command | Result |
| --- | --- |
| `make test-unit` | Runs the TrackerKit unit tests on the Mac in a few seconds. |
| `make test` | Runs all unit tests and UI tests on the iOS simulator. |
| `make test-ui` | Runs only the UI tests. |
| `make media` | Makes the README images in `docs/media` and the App Store screenshots in `build/marketing`. |
| `make build-release` | Builds the Release configuration. Use it to make sure that debug-only code does not break the release build. |
| `make lint` | Examines the source code with `swift-format` in strict mode. |
| `make format` | Formats the source code. |

## Documentation

- [Architecture](docs/ARCHITECTURE.md): The modules, the data flow, the data model, and the notification pipeline, with diagrams.
- [Development](docs/DEVELOPMENT.md): Procedures to add features, change the data model, and test changes.
- [AGENTS.md](AGENTS.md): Rules for AI agents that work on this repository.
