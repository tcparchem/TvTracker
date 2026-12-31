# TV Tracker

**Know when the next episode of your shows comes out, and where to watch it.**
For iPhone, iPad, and Mac. It syncs through your private iCloud account.

<p align="center">
  <picture><source media="(prefers-color-scheme: dark)" srcset="docs/media/hero-dark.jpg"><img src="docs/media/hero-light.jpg" alt="TV Tracker on iPhone: the Watching list, the calendar, and a show page" width="100%"></picture>
</p>

<p align="center">
  <a href="#what-it-does">What it does</a> ·
  <a href="#privacy">Privacy</a> ·
  <a href="#build-and-run">Build and run</a> ·
  <a href="docs/USER_GUIDE.md">User guide</a>
</p>

## Screenshots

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

The images show sample data.

## What it does

| Feature | What you get |
| --- | --- |
| **Lists** | **Watching**, **Watchlist**, and **Watched**. |
| **Progress** | Your next episode, and how many episodes you are behind. |
| **Spoiler protection** | Later episodes stay hidden until you watch them. |
| **Calendar** | New episodes and your plans, by month, week, or day. |
| **Watch plans** | A reminder at the time that you choose to watch. |
| **Alerts** | New episodes, new seasons, and premieres. |
| **Where to Watch** | Streaming services and stores in your country. Needs a [TMDB token](docs/DEVELOPMENT.md#add-the-tmdb-token). |
| **Widgets** | **Up Next** on the Home Screen and the Lock Screen. |
| **Siri and Shortcuts** | Ask what is on tonight, or mark a show watched. |
| **Apple Calendar** | Optional copy of your plans in the Calendar app. |

The [user guide](docs/USER_GUIDE.md) tells you how to use each feature.

## Privacy

- Your data stays on your devices and in your private iCloud database.
- The app has no account, no analytics, and no telemetry.
- The app requests public show data from TVmaze, and from TMDB if you add a token.

For the details, refer to [Privacy and iCloud sync](docs/USER_GUIDE.md#privacy-and-icloud-sync).

## Build and run

You need macOS with Xcode 27.2 or later, and the iOS 27.3 simulator runtime.
The app runs on iOS 27.2 or later, and on macOS 27.2 or later.

1. Open `TvTracker.xcodeproj` in Xcode.
2. Select the `TvTracker` scheme.
3. Select a simulator, or **My Mac (Mac Catalyst)**.
4. Push **Run** (⌘R).

The simulator needs no setup. To use a Mac or an iPhone, first [set your own signing team](docs/DEVELOPMENT.md#send-a-build-to-your-iphone).

```bash
make test-unit   # Unit tests on the Mac
make test        # All tests on the simulator
make lint        # Lint
```

## Documentation

| Document | Contents |
| --- | --- |
| [User guide](docs/USER_GUIDE.md) | How to use the app. |
| [Development](docs/DEVELOPMENT.md) | Setup and procedures to change the app. |
| [Architecture](docs/ARCHITECTURE.md) | Modules, data flow, and data model. |
| [AGENTS.md](AGENTS.md) | Rules for AI agents. |

## Data source

Show data comes from the [TVmaze API](https://www.tvmaze.com/api), with the [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/) license.

**Where to Watch** data comes from [JustWatch](https://www.justwatch.com) through the [TMDB API](https://developer.themoviedb.org).
This product uses the TMDB API but is not endorsed or certified by TMDB.

## License

The source code has the [Apache License 2.0](LICENSE).
If you share this code or your version of it, include the [NOTICE](NOTICE) file.

The license does not include these items:

- The name **TV Tracker** and the app icon.
- The saved TVmaze and TMDB responses in the test fixtures. Their owners' terms apply.
