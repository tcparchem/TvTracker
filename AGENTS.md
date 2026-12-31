# AGENTS.md

This file gives the rules for AI agents that work on this repository.
Obey all rules. If a rule and a request do not agree, ask the owner.

## Read first

1. Read [docs/USER_GUIDE.md](docs/USER_GUIDE.md) for the features.
2. Read [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) for the modules, the data flow, and the data model.
3. Read [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md) for the procedures. Use the correct procedure for your change.

## Commands

| Task | Command |
| --- | --- |
| Unit tests (fast, on the Mac) | `make test-unit` |
| All tests on the simulator | `make test` |
| UI tests only | `make test-ui` |
| Lint | `make lint` |
| Format | `make format` |
| Build | `make build` |
| Mac Catalyst build | `make build-mac` |
| Send to an iPhone | `make device DEVICE=<udid>` |
| Release build | `make build-release` |
| README and App Store images | `make media` |

The default simulator is iPhone 18 Pro with iOS 27.3. To use a different simulator, set `SIMULATOR`, for example `make test SIMULATOR="iPhone 18 Pro Max"`.

## Architecture rules

- Put all logic in the `TrackerKit` package. Keep the `TvTracker` app target for SwiftUI views and the object graph only.
- Make all changes to tracked shows through `ShowLibrary`.
- Make all user-visible date and time text with `ReleaseFormatter`.
- Make all alert rules and alert text in `NotificationPlanner`.
- Get show data only through the `ShowCatalog` protocol.
- Use Swift 6 strict concurrency. Do not add `@unchecked Sendable` or `nonisolated(unsafe)`.
- Use `@Observable` for state objects. Do not use `ObservableObject`.
- Use `String(localized:)` for all user-visible text. In `TrackerKit`, add `bundle: .module`.
- Put developer tools inside `#if DEBUG`. Run `make build-release` after each change to debug-only code.

## Data rules

- Do not change a stored property of `TrackedShow` without a new schema version. Obey the procedure "Change the stored data" in `docs/DEVELOPMENT.md`.
- Do not change a frozen schema (`SchemaV1` to `SchemaV5`).
- Do not change the fields of `Episode`, `AiringSlot`, `SeasonSummary`, or `WatchPlan`. The store keeps them in each record.
- The store syncs through CloudKit. In a new schema, only add properties. Give each one a default value or make it optional. Do not add unique constraints.
- Use `ShowLibrary.trackedShow(id:)` to find a show. There can be duplicates for a short time while devices sync.
- Add a migration test for each new schema version.

- Do not open the SwiftData store in the widget extension. Send data to the widgets through `WidgetStore` only.

## Privacy rules

- Keep user data on the device and in the private iCloud database of the user. Do not use a public or shared CloudKit database.
- Do not add analytics, telemetry, crash reports, accounts, or a server.
- Update `TvTracker/PrivacyInfo.xcprivacy` when you use an API that has a required reason.
- Do not put API keys or other secrets in the repository. Put them in `Config/Secrets.xcconfig`, which git ignores.

## Data source rules

- Keep the credit to TVmaze in Search, Settings, and the show page. The TVmaze license (CC BY-SA) makes this credit necessary.
- Obey the TVmaze rate limit. Keep the limit on concurrent requests in `ShowLibrary` and the backoff in `APITransport`.
- Keep the credit to TMDB and JustWatch in Settings and in the **Where to Watch** section. The TMDB terms of use make this credit necessary.
- Do not store TMDB watch provider data. Load it when the show page opens.

## Test rules

- Add or change tests for each change in behavior.
- Do not use the network in tests.
- Give a fixed date, calendar, and time zone to each test that uses dates.
- Find UI elements by `accessibilityIdentifier` where possible.
- Make sure that all tests pass, that lint shows no errors, and that the build has no warnings.
- If you find a failed test, a lint error, a warning, or a flaky test, repair it. Do this also if your change did not cause it.

## Bug rules

1. Reproduce the bug first, in a test or in the simulator, as a user sees it.
2. Find the cause.
3. Repair the cause, not the symptom.
4. Add a test that fails without the repair.

## UI rules

- Use system components and Liquid Glass styles. Do not make custom versions of system controls.
- Support Dynamic Type, dark mode, and VoiceOver.
- Examine each visual change with the screenshot tour in light mode and in dark mode. Repair all visual errors that you find.

## Documentation rules

- Write all documentation in ASD-STE100 Simplified Technical English. This includes `README.md`, the files in `docs/`, and this file.
- Use short sentences: a maximum of 20 words in a procedure and 25 words in a description.
- Use the active voice and the imperative in procedures. Write one instruction in each sentence.
- Do not use the em dash character. Use a hyphen, a colon, or two sentences.
- Do not change files that a tool makes, or `CHANGELOG.md` files.

## Commit rules

- Write a short summary line in the imperative, then a body that tells why.
- Do not add an AI agent as a co-author.
- Do not commit generated build output (`build/`, `.build/`, `*.xcresult`).
