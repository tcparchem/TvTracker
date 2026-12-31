# Development

This document gives the procedures to change TV Tracker.
For the structure of the code, refer to [ARCHITECTURE.md](ARCHITECTURE.md).

## Prepare the environment

1. Install Xcode 27.2 or later.
2. Install the iOS 27.3 simulator runtime:

   ```bash
   xcodebuild -downloadPlatform iOS
   ```

3. Run the unit tests to make sure that the toolchain works:

   ```bash
   make test-unit
   ```

NOTE: The `Makefile` sets `DEVELOPER_DIR` to `/Applications/Xcode.app/Contents/Developer`. Thus, the commands work also when `xcode-select` points to the Command Line Tools.

## Add the TMDB token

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

## Sample data

To see the app with sample data and no network, add these launch arguments to the scheme:

```text
-ui-testing -seed-library
```

## Send a build to your iPhone

Before the first build, set up the signing of the project:

1. Make sure that you are a member of the Apple Developer Program. iCloud sync does not operate with a free Personal Team.
2. Select the `TvTracker` target.
3. In **Signing & Capabilities**, select your development team.
4. If you change the bundle identifier `com.trevor.TvTracker`, also change the iCloud container `iCloud.com.trevor.TvTracker`. Change it in `TvTracker.entitlements` and in `TrackerStore.iCloudContainerIdentifier`.

Set up the Mac and the iPhone one time:

1. In Xcode, open **Settings > Accounts** and add your Apple Account.
2. Connect the iPhone to the Mac with a cable, and unlock it.
3. Tap **Trust** on the iPhone.
4. On the iPhone, turn on **Settings > Privacy & Security > Developer Mode**.
5. Run `xcrun devicectl list devices` to make sure that the iPhone is in the list.
6. Run `xcrun xctrace list devices` to get the UDID of the iPhone.

Send each new build:

1. Connect the Mac and the iPhone to the same network, or connect the cable.
2. Unlock the iPhone.
3. Run `make device DEVICE=<udid>`.

The iPhone must have iOS 27.2 or later.
To send builds when you are not on the same network, use TestFlight.

## Developer menu

Debug builds have a developer menu. Release builds do not have it.

1. Shake the device. In the simulator, select **Device > Shake** (⌃⌘Z).
2. Alternatively, open **Settings** and select **Developer Menu**.
3. Select **Network Traffic** to see each request to TVmaze, with its status, time, headers, and body.
4. Select a request, then tap the copy button to copy it as a `curl` command.

The log stays in memory only. The app deletes it when the app stops. The log does not include poster images.

## Test layers

| Layer | Location | Framework | Command |
| --- | --- | --- | --- |
| Unit tests | `Packages/TrackerKit/Tests/TrackerKitTests` | Swift Testing | `make test-unit` |
| UI tests | `TvTrackerUITests/TvTrackerUITests.swift` | XCUIAutomation | `make test-ui` |
| Screenshot tour | `TvTrackerUITests/ScreenshotTour.swift` | XCUIAutomation | `make test-ui` |
| All tests | `TvTracker.xctestplan` | Both | `make test` |

Rules for tests:

- Put all logic in `TrackerKit`, so that a unit test can examine it.
- Do not use the network in tests. Use `MockHTTPClient`, `StubCatalog`, or `SampleCatalog`.
- Use saved TVmaze responses in `Tests/TrackerKitTests/Fixtures` for decoder tests.
- Give a fixed `now` and a fixed `Calendar` to the type that you test. Do not use the device clock or the device time zone.
- Use `TrackerStore.makeContainer(inMemory: true)` for SwiftData tests.
- Use `InMemoryNotificationCenter` for notification tests.

## Add a field from TVmaze

Use this procedure when the app must show more data from the API.

1. Find the field in the [TVmaze API documentation](https://www.tvmaze.com/api).
2. Add the field as an optional property to the DTO in `Networking/TVMaze/TVMazeDTOs.swift`.
3. Add the field to the domain type, for example `ShowDetails`.
4. Map the field in `Networking/TVMaze/TVMazeMapping.swift`.
5. If the app must store the field, do the procedure in [Change the stored data](#change-the-stored-data).
6. Save a new API response in `Fixtures` if the current fixtures do not have the field.
7. Add a test to `TVMazeMappingTests`.

## Change the stored data

Use this procedure for each change to a stored property of `TrackedShow`.
A change to a stored property without a new schema version can stop the app at launch.

WARNING: The store syncs through CloudKit. Only add properties. Do not remove, rename, or change the type of a property. Do not add a unique constraint.

1. Copy `Persistence/SchemaV6.swift` to `Persistence/SchemaV7.swift`.
2. In `SchemaV7.swift`, change the enum name to `SchemaV7` and the version to `Schema.Version(7, 0, 0)`.
3. Add the property to `SchemaV7.TrackedShow`. Give it a default value or make it optional.
4. Change `public typealias TrackedShow` to `SchemaV7.TrackedShow`.
5. Freeze `SchemaV6`. Remove all methods and computed properties. Keep each stored property with the same name, type, attributes, and default value. Refer to `SchemaV5.swift` for an example.
6. In `TrackerStore.swift`, add `SchemaV7.self` to `schemas`.
7. Add a `migrateV6toV7` stage to `stages`. Use `.lightweight` if the data does not change. If the new data comes from TVmaze, use `.custom` and set `lastRefreshedAt` to `nil` in `didMigrate`.
8. Change `currentSchema` to `SchemaV7`.
9. Add a test to `MigrationTests` that saves a `SchemaV6` store on disk and opens it with `TrackerStore.makeContainer(url:)`.
10. Run `make test-unit`. Make sure that `CloudKitCompatibilityTests` passes.
11. Before a TestFlight or App Store release, deploy the schema to production in the [CloudKit Console](https://icloud.developer.apple.com).

WARNING: Do not change the fields of `Episode` or `AiringSlot`. All schema versions store these types. Make a new type instead.

## Add a screen or a tab

1. Make a folder in `TvTracker/Features` for the screen.
2. Put the logic in `TrackerKit` as a value type or an `@Observable` class.
3. Read stored shows with `@Query`. Use `TrackedShow.predicate(for:)` to filter by status.
4. Make all changes to shows through `ShowLibrary`. Do not change a `TrackedShow` directly in a view.
5. For a new tab, add a case to `AppRouter.AppTab` and a `Tab` to `RootView`.
6. Add `.settingsToolbarItem()` to the navigation content of each top-level tab.
7. Add a `#Preview` with the `.sampleLibrary` trait.
8. Add an `accessibilityIdentifier` to each control that a UI test must find.
9. Add a UI test and a step in `ScreenshotTour`.

## Add a notification type

1. Decide if the alert has a time in the future or if the app sends it immediately.
2. For a scheduled alert, add the rule to `NotificationPlanner.plan(for:preferences:now:)`. Use the `episode-` identifier prefix.
3. For an immediate alert, make a `PlannedNotification` with `fireComponents: nil`. Use an identifier that does not start with `episode-`.
4. Put the alert text in `NotificationPlanner`. Use `String(localized:bundle:locale:)` with `bundle: .module`.
5. If the user must be able to turn the alert off, do the procedure in [Add a user setting](#add-a-user-setting).
6. Add tests to `NotificationPlannerTests` and `EpisodeNotificationsTests`.

## Add a user setting

1. Add a property with a default value to `NotificationPreferences`, or to a new `Codable` struct.
2. Decode the property with `decodeIfPresent` and the default value. This keeps the values that older versions saved.
3. Add the control to `SettingsView`.
4. If the setting changes alerts, `PreferencesStore.onChange` already calls `setNeedsReschedule()`.
5. Add a test that decodes JSON from an older version.

## Add a data source

1. Make a type that conforms to `ShowCatalog`.
2. Map all errors to `CatalogError`.
3. Give the type an `HTTPClient` parameter, so that tests can use `MockHTTPClient`.
4. Change `AppDependencies.makeForLaunch()` to use the new type.
5. If the source must have an API key, do not put the key in the repository. Ask the owner how to supply the key.

## Add an API key

1. Add the build setting with an empty value to `Config/TvTracker.xcconfig`.
2. Add the setting with a placeholder value to `Config/Secrets.example.xcconfig`.
3. Add a key to `TvTracker/Info.plist` with the value `$(SETTING_NAME)`.
4. Read the key with `Bundle.main.object(forInfoDictionaryKey:)`. Use `TMDBClient.accessToken(fromBuildSetting:)` as an example. It ignores an empty value.
5. If the API sends the key in a header, add the header name to `NetworkLog.secretHeaders`.
6. Make the feature operate without the key. UI tests and other developers do not have it.

## Add a developer tool

1. Put the tool code in `TvTracker/Features/Developer`.
2. Put all of the tool code inside `#if DEBUG`.
3. Add a link to the tool in `DeveloperMenuList`.
4. If a view outside the folder calls the tool, give that call a release version that does nothing. Refer to `developerMenuOnShake()`.
5. Run `make build-release`. Make sure that the build succeeds.

NOTE: SwiftUI compiles `#Preview` blocks in all configurations. A preview can use `.sampleLibrary` because `PreviewSupport.swift` has a release version of it.

## Examine UI changes

Do these steps for each visual change:

1. Run the screenshot tour in light mode:

   ```bash
   xcrun simctl ui booted appearance light
   make test-ui
   ```

2. Export the screenshots:

   ```bash
   xcrun xcresulttool export attachments --path <result bundle> --output-path screenshots
   ```

3. Examine each screenshot. Look for clipped text, bad alignment, and low contrast.
4. Do steps 1 to 3 again in dark mode (`appearance dark`).

## Make the product images

The README shows product images in `docs/media`. The script `Tools/Marketing/MakeMedia.swift` makes them from the screenshot tour.
The tour uses sample data. Debug builds draw sample posters with `SampleArtwork`, so the tour does not use the network.

1. Make sure that the iPhone 18 Pro Max simulator with iOS 27.3 is available.
2. Run `make media`. This takes approximately 3 minutes.
3. Examine each image in `docs/media`. Look for clipped text, bad alignment, and low contrast.
4. Commit the changed images in `docs/media`.

The script also writes App Store screenshots (1320 x 2868 pixels) to `build/marketing`. Git ignores this folder.
To change only the layout or the text of the images, run `make media MEDIA_ARGS=--skip-capture`. This uses the screenshots of the last run.
To use a different simulator, set `MEDIA_SIMULATOR`, for example `make media MEDIA_SIMULATOR="iPhone 18 Pro"`.

When you add a feature that a user can see, add a panel to `panels` in `MakeMedia.swift`.

## Before a commit

1. Run `make format`.
2. Run `make lint`. Make sure that it shows no errors.
3. Run `make test`. Make sure that all tests pass.
4. Run `make build-release`. Make sure that the build succeeds.
5. Make sure that the builds have no warnings.

## Test iCloud sync

1. Sign in to iCloud on two devices or simulators with the same Apple Account.
2. Run the app on the two devices.
3. Open **Settings** in the app. Make sure that it shows **Syncing with iCloud** and a **Last Synced** time.
4. Add a show on the first device.
5. Wait for the show to appear on the second device. This can take some minutes on a simulator.
6. To examine the records, open the [CloudKit Console](https://icloud.developer.apple.com) and select `iCloud.com.trevor.TvTracker`.

NOTE: The error `CKAccountStatusNoAccount` in the log is correct when no iCloud account is signed in. The app then keeps the data on the device.

## Test the calendar export

1. Grant calendar access to the app on the simulator:

   ```bash
   xcrun simctl privacy booted grant calendar com.trevor.TvTracker
   ```

2. Launch the app with sample data and the calendar export:

   ```bash
   xcrun simctl launch booted com.trevor.TvTracker -ui-testing -seed-library -calendar-export
   ```

3. Open the Calendar app on the simulator. Make sure that the "TV Tracker" calendar shows the two sample plans.

## Test the widgets

1. Open **Developer Menu > Widget Preview** in a debug build. The preview shows all widget sizes with the data of the app.
2. To examine the shared files, find the App Group container:

   ```bash
   xcrun simctl get_app_container booted com.trevor.TvTracker group.com.trevor.TvTracker
   ```

3. Add the **Up Next** widget to the Home Screen of the simulator. Tap a check mark, then open the app. Make sure that the episode shows as watched.

NOTE: The App Group must be registered for the team. If a device build fails because the App Group is not registered, run `xcodebuild` with `-allowProvisioningUpdates` one time.

## Problems and remedies

| Problem | Cause | Remedy |
| --- | --- | --- |
| `tool 'xcodebuild' requires Xcode` | `xcode-select` points to the Command Line Tools | Use the `Makefile`, or run `sudo xcode-select -s /Applications/Xcode.app/Contents/Developer` |
| Simulator is in the `Shutdown` state | `xcodebuild test` stopped the simulator | Run `xcrun simctl boot <device>` |
| UI test cannot find a tab button | The tab bar collapsed after a scroll | Use the `selectTab(_:_:)` helper |
| UI test cannot find a list row | The list loads only the rows near the screen | Use the `scroll(_:toReveal:)` helper |
| UI test types into the keyboard instead of a tab | The keyboard covers the tab bar | Dismiss the keyboard first |
