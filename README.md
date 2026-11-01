# TV Tracker

TV Tracker is a small iOS app for the TV shows that you watch.
It shows the platform of each show and the date and time of the next episode.
It keeps all of your data on your device.

## Features

- **Watching**: Shows that you watch now. The app puts each show in a group for the release day of its next episode. The groups are **Today**, **Tomorrow**, each day of this week, **Later**, and **No Upcoming Episodes**.
- **Calendar**: The episodes of your shows in a month view, a week view, or a day view. Each dot on the month grid is one episode. The color of the dot shows the platform.
- **Watchlist**: Shows that you want to watch later, for example shows that a friend recommends. You can record the name of the friend.
- **Watched**: Shows that you finished. The app tells you when a finished show has a new episode.
- **Search**: Find a show by its name. Tap **+** to add the show to **Watching**. Touch and hold **+** to add the show to the **Watchlist** or to **Watched**.
- **Show page**: The next episode, the last episode, and the weekly time slot in your time zone. The page also has links to IMDb and TVmaze, and a platform that you can change.
- **Episode guide**: All seasons and episodes of a show, with dates, runtimes, and summaries. This includes shows that have ended.
- **Episode alerts**: One notification on the day of each new episode of a show that you watch. The notification gives the release time in your current time zone.
- **New season alerts**: A notification when a show that you watch or watched gets a renewal, a new season, or a premiere date. You also get a notification on the day of the premiere.
- **Settings**: Tap the gear button to turn alerts on or off and to change the alert time.

Swipe right on a row to move a show to a different list. Swipe left on a row to remove the show.

## Privacy

TV Tracker stores your shows only on your device with SwiftData. CloudKit sync is off.
The app has no account, no analytics, and no telemetry.
The app sends only anonymous requests for public show data and posters to TVmaze.

## Data source

The show data comes from the [TVmaze API](https://www.tvmaze.com/api).
This API does not use an API key.
The TVmaze data has the [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/) license.
The app shows credit to TVmaze in Search, in Settings, and on each show page.

## Requirements

- macOS with Xcode 27.2 or later
- The iOS 27.2 simulator runtime
- A device or simulator with iOS 27.2 or later

## Build and run

1. Open `TvTracker.xcodeproj` in Xcode.
2. Select the `TvTracker` scheme.
3. Select a simulator, for example iPhone 18 Pro.
4. Push **Run** (⌘R).

To run the app on an iPhone, do these steps first:

1. Select the `TvTracker` target.
2. In **Signing & Capabilities**, select your development team.
3. If necessary, change the bundle identifier `com.trevor.TvTracker`.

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
| `make lint` | Examines the source code with `swift-format` in strict mode. |
| `make format` | Formats the source code. |

## Documentation

- [Architecture](docs/ARCHITECTURE.md): The modules, the data flow, the data model, and the notification pipeline, with diagrams.
- [Development](docs/DEVELOPMENT.md): Procedures to add features, change the data model, and test changes.
- [AGENTS.md](AGENTS.md): Rules for AI agents that work on this repository.
