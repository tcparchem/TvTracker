import SwiftUI
import TrackerKit
import UIKit

/// App settings: episode alerts and information about the app.
struct SettingsView: View {
    @Environment(PreferencesStore.self) private var preferences
    @Environment(EpisodeNotifications.self) private var notifications
    @Environment(\.whereToWatch) private var whereToWatch
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        @Bindable var preferences = preferences
        NavigationStack {
            Form {
                Section {
                    Toggle("New Episode Alerts", isOn: $preferences.notifications.isEnabled)
                        .accessibilityIdentifier("alertsToggle")
                    if preferences.notifications.isEnabled {
                        Picker("Alert Me", selection: $preferences.notifications.timing) {
                            Text("On Release Day").tag(NotificationPreferences.Timing.releaseDay)
                            Text("When It Airs").tag(NotificationPreferences.Timing.atRelease)
                        }
                        .accessibilityIdentifier("alertTimingPicker")
                        DatePicker(
                            preferences.notifications.timing == .releaseDay ? "Alert Time" : "Streaming Drops",
                            selection: reminderTime,
                            displayedComponents: .hourAndMinute
                        )
                    }
                } header: {
                    Text("New Episodes")
                } footer: {
                    Text(notificationsFooter)
                }

                Section {
                    Toggle("New Seasons & Renewals", isOn: $preferences.notifications.seasonAlertsEnabled)
                        .accessibilityIdentifier("seasonAlertsToggle")
                } header: {
                    Text("New Seasons")
                } footer: {
                    Text(
                        "For shows you're watching or have watched: an alert when one is renewed, gets a new season or a premiere date, and on premiere day. Finished shows also alert you a week before."
                    )
                }

                Section {
                    Toggle("Hide Spoilers", isOn: $preferences.display.hidesSpoilers)
                        .accessibilityIdentifier("hideSpoilersToggle")
                } header: {
                    Text("Spoilers")
                } footer: {
                    Text(
                        "Hides the titles and summaries of episodes after your next one, until you watch them. Tap a hidden episode in the episode guide to show it."
                    )
                }

                Section {
                    Toggle("Plan Reminders", isOn: $preferences.notifications.planRemindersEnabled)
                        .accessibilityIdentifier("planRemindersToggle")
                } header: {
                    Text("Watch Plans")
                } footer: {
                    Text("At the time you planned to watch an episode, get an alert with a button to mark it watched.")
                }

                CalendarExportSection()

                if preferences.notifications.isEnabled || preferences.notifications.seasonAlertsEnabled
                    || preferences.notifications.planRemindersEnabled
                {
                    PermissionSection()
                }

                ICloudSection()

                #if DEBUG
                    Section("Developer") {
                        NavigationLink("Developer Menu") {
                            DeveloperMenuList()
                                .navigationTitle("Developer")
                        }
                        .accessibilityIdentifier("developerMenuLink")
                    }
                #endif

                Section {
                    LabeledContent("Version", value: Self.version)
                    Link(destination: URL(string: "https://www.tvmaze.com")!) {
                        Label("Show Data from TVmaze", systemImage: "safari")
                    }
                    if whereToWatch != nil {
                        Link(destination: URL(string: "https://www.themoviedb.org")!) {
                            Label("Streaming Data from TMDB", systemImage: "safari")
                        }
                        Link(destination: URL(string: "https://www.justwatch.com")!) {
                            Label("Streaming Offers from JustWatch", systemImage: "safari")
                        }
                    }
                } header: {
                    Text("About")
                } footer: {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("TV Tracker has no account and collects no data.")
                        if whereToWatch != nil {
                            Text("This product uses the TMDB API but is not endorsed or certified by TMDB.")
                        }
                    }
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .close) { dismiss() }
                        .accessibilityIdentifier("closeSettingsButton")
                }
            }
            .task {
                await notifications.refreshAuthorization()
            }
        }
    }

    private var notificationsFooter: String {
        guard preferences.notifications.isEnabled else {
            return String(localized: "Turn on to get an alert when shows you're watching have a new episode.")
        }
        let timing =
            switch preferences.notifications.timing {
            case .releaseDay:
                String(
                    localized:
                        "On the day an episode comes out, you'll get an alert at this time saying when it airs in your time zone."
                )
            case .atRelease:
                String(
                    localized:
                        "You'll get an alert as each episode airs. Streaming releases without a set time alert at this time instead."
                )
            }
        return timing + " " + String(localized: "To silence a single show, turn off alerts on its page.")
    }

    /// The reminder hour and minute, as a date today for `DatePicker`.
    private var reminderTime: Binding<Date> {
        Binding {
            Calendar.current.date(
                bySettingHour: preferences.notifications.reminderHour,
                minute: preferences.notifications.reminderMinute,
                second: 0,
                of: .now
            ) ?? .now
        } set: { date in
            let components = Calendar.current.dateComponents([.hour, .minute], from: date)
            preferences.notifications.reminderHour = components.hour ?? 9
            preferences.notifications.reminderMinute = components.minute ?? 0
        }
    }

    private static var version: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "\(version) (\(build))"
    }
}

/// Adds watch plans to the Calendar app.
private struct CalendarExportSection: View {
    @Environment(PlanCalendarExporter.self) private var exporter
    @Environment(\.openURL) private var openURL

    var body: some View {
        if exporter.isSupported {
            Section {
                Toggle(
                    "Add Plans to Calendar",
                    isOn: Binding(
                        get: { exporter.isEnabled },
                        set: { enabled in Task { await exporter.setEnabled(enabled) } }
                    )
                )
                .accessibilityIdentifier("calendarExportToggle")
                if exporter.access == .denied {
                    Label("Calendar access is off for TV Tracker.", systemImage: "calendar.badge.exclamationmark")
                        .foregroundStyle(.secondary)
                    Button("Open Settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    }
                }
                if let error = exporter.lastError {
                    Label(error, systemImage: "exclamationmark.triangle")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            } footer: {
                Text(
                    "Adds your watch plans to a “TV Tracker” calendar in the Calendar app and keeps them up to date. TV Tracker reads only that calendar."
                )
            }
        }
    }
}

/// Whether the library syncs with iCloud, when it last synced, and what to do when it can't.
private struct ICloudSection: View {
    @Environment(ICloudSync.self) private var iCloudSync
    @Environment(ShowLibrary.self) private var library
    @Environment(\.openURL) private var openURL

    var body: some View {
        Section {
            switch iCloudSync.status {
            case .off:
                Label("Sync is off in this build", systemImage: "icloud.slash")
            case .checking:
                Label {
                    Text("Checking iCloud…")
                } icon: {
                    ProgressView()
                }
            case .syncing:
                Label("Syncing with iCloud", systemImage: "checkmark.icloud")
                    .foregroundStyle(.tint)
                lastSynced
                syncNowButton
                if let message = iCloudSync.activity.lastErrorMessage {
                    Label(message, systemImage: "exclamationmark.icloud")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("syncErrorLabel")
                }
            case .noAccount:
                Label("Sign in to iCloud to sync your shows", systemImage: "icloud.slash")
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
            case .restricted:
                Label("iCloud is restricted on this device", systemImage: "exclamationmark.icloud")
            case .unavailable:
                Label("iCloud is unavailable right now", systemImage: "exclamationmark.icloud")
                syncNowButton
            }
        } header: {
            Text("iCloud")
        } footer: {
            Text(
                "Your shows, watched episodes, plans, and watchlist sync to your private iCloud account, so they stay after you delete the app. Changes from your other devices arrive automatically. Alert settings stay on each device."
            )
        }
        .accessibilityIdentifier("iCloudStatus")
    }

    /// "Last Synced 2 min ago", kept current while the screen is open.
    private var lastSynced: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            LabeledContent("Last Synced") {
                if let date = iCloudSync.activity.lastSyncDate {
                    Text(date.formatted(.relative(presentation: .named, unitsStyle: .abbreviated)))
                } else {
                    Text("Not Yet")
                }
            }
            .id(context.date)
            .accessibilityIdentifier("lastSyncedLabel")
        }
    }

    private var syncNowButton: some View {
        Button {
            Task { await iCloudSync.syncNow(library: library) }
        } label: {
            HStack {
                Label("Sync Now", systemImage: "arrow.triangle.2.circlepath.icloud")
                Spacer()
                if iCloudSync.isSyncing { ProgressView() }
            }
        }
        .disabled(iCloudSync.isSyncing)
        .accessibilityIdentifier("syncNowButton")
    }
}

/// Explains what to do when the system permission is missing.
private struct PermissionSection: View {
    @Environment(EpisodeNotifications.self) private var notifications
    @Environment(\.openURL) private var openURL

    var body: some View {
        switch notifications.authorization {
        case .authorized:
            EmptyView()
        case .notDetermined:
            Section {
                Button("Allow Notifications") {
                    Task { await notifications.requestAuthorization() }
                }
            }
        case .denied:
            Section {
                Label("Notifications are turned off for TV Tracker.", systemImage: "bell.slash")
                    .foregroundStyle(.secondary)
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                }
            }
        }
    }
}

/// Adds the gear button that opens Settings.
private struct SettingsToolbarItem: ViewModifier {
    @State private var isPresented = false

    func body(content: Content) -> some View {
        content
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Settings", systemImage: "gearshape") { isPresented = true }
                        .accessibilityIdentifier("settingsButton")
                }
            }
            .sheet(isPresented: $isPresented) {
                SettingsView()
            }
    }
}

extension View {
    func settingsToolbarItem() -> some View {
        modifier(SettingsToolbarItem())
    }
}

#Preview(traits: .sampleLibrary) {
    SettingsView()
}
