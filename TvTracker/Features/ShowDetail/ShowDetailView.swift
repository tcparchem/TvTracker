import SwiftData
import SwiftUI
import TrackerKit

/// Everything about one tracked show, plus controls to change its status and platform.
struct ShowDetailView: View {
    let show: TrackedShow

    @Environment(ShowLibrary.self) private var library
    @Environment(PreferencesStore.self) private var preferences
    @Environment(\.dismiss) private var dismiss
    @State private var isConfirmingRemoval = false
    @State private var isRemoving = false
    @State private var platformDraft = ""
    @FocusState private var isEditingPlatform: Bool

    var body: some View {
        if show.isDeleted {
            ContentUnavailableView("Show Removed", systemImage: "tv.slash")
        } else {
            content
        }
    }

    private var content: some View {
        let formatter = ReleaseFormatter()
        return List {
            ShowDetailHeader(show: show)

            Section {
                Picker("Status", selection: statusBinding) {
                    ForEach(WatchStatus.allCases) { status in
                        Text(status.localizedName).tag(status)
                    }
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }

            let upcomingEpisode = show.nextEpisode.flatMap { episode in
                formatter.schedule.window(for: episode) == .unscheduled ? nil : episode
            }
            if let upcomingEpisode {
                Section("Next Episode") {
                    EpisodeSummary(episode: upcomingEpisode, formatter: formatter, showsRelativeDate: true)
                }
            }

            if let episode = show.previousEpisode {
                Section("Last Episode") {
                    EpisodeSummary(episode: episode, formatter: formatter, showsRelativeDate: false)
                }
            }

            Section("Schedule") {
                // Between seasons the catalog keeps the old slot, which would be misleading.
                if upcomingEpisode != nil, let slot = show.airingSlot,
                    let description = formatter.description(of: slot)
                {
                    LabeledContent("Airs", value: description)
                }
                LabeledContent("Status", value: show.runStatus.localizedName)
            }

            Section {
                Toggle("Episode Alerts", isOn: alertsBinding)
                    .disabled(show.watchStatus != .watching)
                    .accessibilityIdentifier("showAlertsToggle")
            } header: {
                Text("Notifications")
            } footer: {
                Text(alertsFooter)
            }

            Section {
                TextField("Platform", text: $platformDraft, prompt: Text(show.platformName ?? "Netflix, Hulu, Plex…"))
                    .focused($isEditingPlatform)
                    .submitLabel(.done)
                    .autocorrectionDisabled()
                    .onSubmit(savePlatform)
                    .accessibilityIdentifier("platformField")
            } header: {
                Text("Watching On")
            } footer: {
                if let platformName = show.platformName {
                    Text("Leave empty to use \(platformName), as listed by TVmaze.")
                } else {
                    Text("Where you watch this show.")
                }
            }

            if let summary = show.summary {
                Section("About") {
                    Text(summary)
                        .font(.callout)
                }
            }

            Section {
                if let webURL = show.webURL {
                    Link(destination: webURL) {
                        Label("View on TVmaze", systemImage: "safari")
                    }
                }
                Button("Remove Show", systemImage: "trash", role: .destructive) {
                    isConfirmingRemoval = true
                }
                .accessibilityIdentifier("removeShowButton")
            } footer: {
                Text("Show information is provided by TVmaze.")
            }
        }
        .listSectionSpacing(.compact)
        .navigationTitle(show.name)
        .navigationBarTitleDisplayMode(.inline)
        .refreshable {
            try? await library.refresh(show)
        }
        .onAppear {
            platformDraft = show.customPlatformName ?? ""
        }
        .onChange(of: isEditingPlatform) { _, isEditing in
            if !isEditing { savePlatform() }
        }
        .onDisappear {
            // Deleting only once the view is gone avoids rendering a deleted model.
            if isRemoving {
                library.remove(show)
            } else {
                savePlatform()
            }
        }
        .confirmationDialog(
            Text("Remove \(show.name)?"),
            isPresented: $isConfirmingRemoval,
            titleVisibility: .visible
        ) {
            Button("Remove Show", role: .destructive) {
                isRemoving = true
                dismiss()
            }
        } message: {
            Text("It will no longer appear in your lists. You can add it again from Search.")
        }
    }

    private var alertsBinding: Binding<Bool> {
        Binding {
            show.notificationsEnabled && show.watchStatus == .watching
        } set: { isEnabled in
            library.setNotificationsEnabled(isEnabled, for: show)
        }
    }

    private var alertsFooter: String {
        guard show.watchStatus == .watching else {
            return String(localized: "Alerts are sent for shows you're watching.")
        }
        guard preferences.notifications.isEnabled else {
            return String(localized: "New episode alerts are turned off in Settings.")
        }
        return String(localized: "Get an alert on the day each new episode comes out.")
    }

    private var statusBinding: Binding<WatchStatus> {
        Binding {
            show.watchStatus
        } set: { status in
            library.setStatus(status, for: show)
        }
    }

    private func savePlatform() {
        guard !show.isDeleted, platformDraft != (show.customPlatformName ?? "") else { return }
        library.setCustomPlatformName(platformDraft, for: show)
    }
}

private struct ShowDetailHeader: View {
    let show: TrackedShow

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            PosterView(url: show.posterURL ?? show.thumbnailURL, width: 110)
            VStack(alignment: .leading, spacing: 8) {
                Text(show.name)
                    .font(.title2.bold())
                    .fixedSize(horizontal: false, vertical: true)
                if let platform = show.displayPlatformName {
                    PlatformBadge(name: platform)
                }
                if let facts = facts {
                    Text(facts)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
        }
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
        .accessibilityElement(children: .combine)
    }

    private var facts: String? {
        var parts: [String] = []
        if let year = show.premieredYear { parts.append(String(year)) }
        parts.append(contentsOf: show.genres.prefix(2))
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

/// An episode's number, title and release date.
private struct EpisodeSummary: View {
    let episode: Episode
    let formatter: ReleaseFormatter
    let showsRelativeDate: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.headline)
            // One Text so a long date wraps naturally instead of squeezing two columns.
            Group {
                if showsRelativeDate {
                    let relative = Text(formatter.relativeRelease(for: episode)).foregroundStyle(.tint)
                    Text("\(formatter.fullRelease(for: episode))  \(relative)")
                } else {
                    Text(formatter.fullRelease(for: episode))
                }
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    private var title: String {
        [episode.code, episode.name.isEmpty ? nil : episode.name]
            .compactMap(\.self)
            .joined(separator: " · ")
    }
}

#Preview(traits: .sampleLibrary) {
    @Previewable @Environment(ShowLibrary.self) var library
    NavigationStack {
        if let show = library.trackedShow(id: 1001) {
            ShowDetailView(show: show)
        }
    }
}
