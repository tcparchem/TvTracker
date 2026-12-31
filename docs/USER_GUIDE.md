# User guide

This document tells you how to use TV Tracker.
For an overview, refer to the [README](../README.md).

- [Lists](#lists)
- [Progress](#progress)
- [Calendar and watch plans](#calendar-and-watch-plans)
- [Alerts](#alerts)
- [Show information](#show-information)
- [Widgets, Siri, and Apple Calendar](#widgets-siri-and-apple-calendar)
- [Privacy and iCloud sync](#privacy-and-icloud-sync)

## Lists

### Watching

This tab has the shows that you watch now.
The app groups them by the release day of the next episode: **Today**, **Tomorrow**, each day of this week, **Later**, and **No Upcoming Episodes**.

### Watchlist

This tab has the shows that you want to watch later.
You can record the name of the friend who recommended a show.

### Watched

This tab has the shows that you finished.
Each row shows the date that you finished the show. The newest is first.
Use the sort and filter button to sort by name, or to see one year only.

A show with new episodes or an announced season has a play button.
Tap it to move the show to **Watching**.

### Add a show

1. Open **Search**.
2. Find the show by its name.
3. Do one of these:
   - Tap **+** to add the show to **Watching**.
   - Touch and hold **+** to add the show to the **Watchlist**.
   - Tap **✓** for a show that you finished. The app marks all of its episodes as watched.

### Move or remove a show

- Touch and hold a show in a list to move it or remove it.
- Swipe right on a row to move the show.
- Swipe left on a row to remove the show.

## Progress

The show page shows the next episode to watch and how many episodes you watched.
The next episode is the first episode that you did not watch after the last episode that you watched.

### Set your place in a show

| Location | Action | Result |
| --- | --- | --- |
| Show page | Tap **Mark S2 E4 Watched**. | Marks the next episode. |
| List | Touch and hold the show. Then select **Mark S2 E4 Watched**. | Marks the next episode. |
| List | Touch and hold the show. Then select **Mark Show as Watched**. | Marks all episodes and moves the show to **Watched**. |
| Episode guide | Tap the circle on an episode. | Marks that episode. |
| Episode guide | Touch and hold an episode. Then select **Mark Watched Up to Here**. | Marks that episode and all episodes before it. |
| Episode guide | Use the checklist button. | Marks a full season or all episodes. |

### Finished shows

When you mark the last episode as watched, the app moves the show from **Watching** to **Watched**.
This occurs only if TVmaze lists no more episodes.
A show in **Watching** that is already finished has a check mark button. Tap it to move the show.

### Episodes behind

For a finished show that you started, the **Watching** tab shows "Up next S2 E4".
For a show that you are behind on, it also shows the count, for example "2 behind".
Before you mark an episode, the count includes only the season that comes out now.

### Spoiler protection

The app hides the titles and summaries of episodes after your next episode, until you watch them.
This applies to the episode guide, the calendar, the show page, the planner, and notifications.

- To show a hidden episode, tap it in the episode guide.
- To turn off the protection, use **Hide Spoilers** in Settings.

## Calendar and watch plans

The calendar shows new episodes and your plans in a month view, a week view, or a day view.
On the month grid, a dot is a new episode and a ring is a plan. The color shows the platform.
Use the **Releases** and **My Plans** buttons to show one or both.

### Plan an episode

You can plan an episode of any show, old or new.
Use one of these methods, then choose a date and time:

- Tap **+** on the calendar.
- Tap **Plan to Watch** on the show page.
- Touch and hold an episode in the calendar or the episode guide.

To move or remove a plan, tap it on the calendar.

At the planned time, you get a reminder.
To mark the episode as watched, touch and hold the reminder. Then tap **Mark Watched**.

## Alerts

| Alert | When you get it |
| --- | --- |
| New episode | On the day of each new episode of a show that you watch. It gives the release time in your time zone. |
| New season | When a show that you watch or watched gets a renewal, a new season, or a premiere date. |
| Premiere | On the day of the premiere. For a show that you watched, also one week before. |

To continue a show that you watched, touch and hold its alert. Then tap **Watch New Season**.
You can also tap the alert, then tap the button on the show page.

To turn alerts on or off, or to change the alert time, tap the gear button.

## Show information

### Show page

The show page has the next episode, the last episode, and the weekly time slot in your time zone.
It also has links to IMDb and TVmaze, and a platform that you can change.

### Where to Watch

This section shows the streaming services that have the show in your country, and the stores that sell it.
To make a service the platform of the show, touch and hold it. Then tap **Watch on**.

This section needs a [TMDB token](DEVELOPMENT.md#add-the-tmdb-token).

### Episode guide

The episode guide has all seasons and episodes, with dates, runtimes, and summaries.
This includes shows that have ended.

## Widgets, Siri, and Apple Calendar

### Widgets

The **Up Next** widget shows the new episodes and plans of the next 7 days.
Add it to the Home Screen (small or medium) or to the Lock Screen.
To mark a released episode as watched, tap its check mark. The app does not open.

### Siri and Shortcuts

Say one of these:

- "What's on tonight in TV Tracker"
- "What's next in Severance on TV Tracker"
- "Mark Severance watched in TV Tracker"

The same actions are in the Shortcuts app. Your shows also appear in Spotlight search.

### Apple Calendar

To put your watch plans in the Calendar app, turn on **Add Plans to Calendar** in Settings.
The app puts them in a "TV Tracker" calendar and keeps the events up to date.
The app reads only its own calendar.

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
