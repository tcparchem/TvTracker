import SwiftData
import SwiftUI
import TrackerKit

/// Everything about one tracked show, plus controls to change its status and platform.
struct ShowDetailView: View {
    let show: TrackedShow

    @Environment(ShowLibrary.self) private var library
    @Environment(PreferencesStore.self) private var preferences
    @Environment(\.whereToWatch) private var whereToWatch
    @Environment(\.dismiss) private var dismiss
    @State private var isConfirmingRemoval = false
    @State private var isRemoving = false
    @State private var platformDraft = ""
    @State private var recommenderDraft = ""
    @FocusState private var editingField: EditableField?

    private enum EditableField {
        case platform
        case recommender
    }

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

            if show.watchStatus == .watched, let comeback = library.comeback(of: show) {
                Section {
                    Button {
                        withAnimation { library.setStatus(.watching, for: show) }
                    } label: {
                        Label(
                            comeback.isNewSeason ? "Watch New Season" : "Watch New Episodes",
                            systemImage: "play.fill"
                        )
                        .labelStyle(.prominent)
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent)
                    .controlSize(.large)
                    .accessibilityIdentifier("watchAgainButton")
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }
            }

            ProgressSection(show: show)

            let upcomingEpisode = show.nextEpisode.flatMap { episode in
                formatter.schedule.window(for: episode) == .unscheduled ? nil : episode
            }
            if let upcomingEpisode {
                Section("Next Episode") {
                    EpisodeSummary(
                        episode: upcomingEpisode,
                        formatter: formatter,
                        showsRelativeDate: true,
                        hidesName: library.hidesSpoilers(of: upcomingEpisode.id, in: show, preferences: preferences)
                    )
                }
            }

            if let episode = show.previousEpisode {
                Section("Last Episode") {
                    EpisodeSummary(
                        episode: episode,
                        formatter: formatter,
                        showsRelativeDate: false,
                        hidesName: library.hidesSpoilers(of: episode.id, in: show, preferences: preferences)
                    )
                }
            }

            if !show.seasons.isEmpty {
                Section {
                    NavigationLink {
                        EpisodeGuideView(show: show)
                    } label: {
                        LabeledContent("Episode Guide", value: seasonCount)
                    }
                    .accessibilityIdentifier("episodeGuideLink")
                }
            }

            if let whereToWatch, let imdbID = show.imdbID {
                WhereToWatchSection(show: show, imdbID: imdbID, whereToWatch: whereToWatch)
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
                Toggle("Alerts", isOn: alertsBinding)
                    .disabled(show.watchStatus == .wantToWatch)
                    .accessibilityIdentifier("showAlertsToggle")
            } header: {
                Text("Notifications")
            } footer: {
                Text(alertsFooter)
            }

            Section {
                TextField("Platform", text: $platformDraft, prompt: Text(show.platformName ?? "Netflix, Hulu, Plex…"))
                    .focused($editingField, equals: .platform)
                    .submitLabel(.done)
                    .autocorrectionDisabled()
                    .onSubmit(saveDrafts)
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

            Section {
                TextField("Recommended By", text: $recommenderDraft, prompt: Text("A friend's name"))
                    .focused($editingField, equals: .recommender)
                    .textContentType(.name)
                    .submitLabel(.done)
                    .onSubmit(saveDrafts)
                    .accessibilityIdentifier("recommenderField")
            } header: {
                Text("Recommended By")
            }

            if let summary = show.summary {
                Section("About") {
                    Text(summary)
                        .font(.callout)
                }
            }

            Section {
                if let imdbURL = show.imdbURL {
                    Link(destination: imdbURL) {
                        Label("View on IMDb", systemImage: "film")
                    }
                    .accessibilityIdentifier("imdbLink")
                }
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
        .readableColumn()
        .listSectionSpacing(.compact)
        .navigationTitle(show.name)
        .navigationBarTitleDisplayMode(.inline)
        .refreshable {
            try? await library.refresh(show)
        }
        .onAppear {
            platformDraft = show.customPlatformName ?? ""
            recommenderDraft = show.recommendedBy ?? ""
        }
        .onChange(of: editingField) { _, field in
            if field == nil { saveDrafts() }
        }
        .onChange(of: show.customPlatformName) { _, name in
            // The platform can change elsewhere, such as in Where to Watch.
            if editingField != .platform { platformDraft = name ?? "" }
        }
        .onDisappear {
            // Deleting only once the view is gone avoids rendering a deleted model.
            if isRemoving {
                library.remove(show)
            } else {
                saveDrafts()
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
            show.notificationsEnabled && show.watchStatus != .wantToWatch
        } set: { isEnabled in
            library.setNotificationsEnabled(isEnabled, for: show)
        }
    }

    private var alertsFooter: String {
        let settings = preferences.notifications
        switch show.watchStatus {
        case .wantToWatch:
            return String(localized: "Alerts start once you're watching the show.")
        case .watching:
            if !settings.isEnabled && !settings.seasonAlertsEnabled {
                return String(localized: "Alerts are turned off in Settings.")
            }
            return String(
                localized: "Get an alert on the day each new episode comes out, and when a new season is announced.")
        case .watched:
            if !settings.seasonAlertsEnabled {
                return String(localized: "New season alerts are turned off in Settings.")
            }
            return String(
                localized:
                    "Get an alert if the show is renewed or dated, a week before a new season, and on premiere day.")
        }
    }

    private var seasonCount: String {
        let count = show.seasons.filter { $0.number != nil }.count
        return count == 1 ? String(localized: "1 Season") : String(localized: "\(count) Seasons")
    }

    private var statusBinding: Binding<WatchStatus> {
        Binding {
            show.watchStatus
        } set: { status in
            library.setStatus(status, for: show)
        }
    }

    private func saveDrafts() {
        guard !show.isDeleted else { return }
        if platformDraft != (show.customPlatformName ?? "") {
            library.setCustomPlatformName(platformDraft, for: show)
        }
        if recommenderDraft != (show.recommendedBy ?? "") {
            library.setRecommendedBy(recommenderDraft, for: show)
        }
    }
}

private struct ShowDetailHeader: View {
    let show: TrackedShow

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            PosterView(url: show.posterURL ?? show.thumbnailURL, width: 110, placeholderURL: show.thumbnailURL)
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
    var hidesName = false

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
        EpisodeText.title(code: episode.code, name: episode.name, hidesName: hidesName)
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
