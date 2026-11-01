import SwiftUI
import TrackerKit
import UIKit

/// App settings: episode alerts and information about the app.
struct SettingsView: View {
    @Environment(PreferencesStore.self) private var preferences
    @Environment(EpisodeNotifications.self) private var notifications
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
                        "For shows you're watching or have watched: an alert when one is renewed, gets a new season or a premiere date, and on premiere day."
                    )
                }

                if preferences.notifications.isEnabled || preferences.notifications.seasonAlertsEnabled {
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
                } header: {
                    Text("About")
                } footer: {
                    Text("TV Tracker has no account and collects no data.")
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

/// Whether the library syncs with iCloud, and what to do when it can't.
private struct ICloudSection: View {
    @Environment(ICloudSync.self) private var iCloudSync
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
            case .noAccount:
                Label("Sign in to iCloud to sync your shows", systemImage: "icloud.slash")
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
            case .restricted:
                Label("iCloud is restricted on this device", systemImage: "exclamationmark.icloud")
            case .unavailable:
                Label("iCloud is unavailable right now", systemImage: "exclamationmark.icloud")
            }
        } header: {
            Text("iCloud")
        } footer: {
            Text(
                "Your shows, watched episodes, and watchlist sync to your private iCloud account, so they stay after you delete the app. Alert settings stay on each device."
            )
        }
        .accessibilityIdentifier("iCloudStatus")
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
