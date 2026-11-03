import SwiftUI
import TrackerKit

/// Every season of a show and its episodes, including finished shows.
struct EpisodeGuideView: View {
    let show: TrackedShow

    @Environment(\.showCatalog) private var catalog
    @Environment(ShowLibrary.self) private var library
    @State private var guide: EpisodeGuide?

    var body: some View {
        Group {
            if let guide {
                GuideList(guide: guide, show: show, formatter: ReleaseFormatter())
            } else {
                ProgressView()
            }
        }
        .navigationTitle("Episodes")
        .navigationSubtitle(show.name)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            guard guide == nil else { return }
            guide = EpisodeGuide(
                catalog: catalog,
                seasons: show.seasons,
                // The season of the next episode to watch, else the one airing now.
                preferredSeason: library.progress(for: show).nextUp?.season ?? show.nextEpisode?.season
                    ?? show.previousEpisode?.season
            )
        }
    }
}

private struct GuideList: View {
    @Bindable var guide: EpisodeGuide
    let show: TrackedShow
    let formatter: ReleaseFormatter

    @Environment(ShowLibrary.self) private var library
    @Environment(PreferencesStore.self) private var preferences
    @Environment(\.planEpisode) private var planEpisode

    var body: some View {
        List {
            if guide.seasons.count > 1 {
                Section {
                    SeasonPicker(seasons: guide.seasons, selection: $guide.selectedSeasonID)
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }

            Section {
                content
            } header: {
                if let season = guide.selectedSeason { SeasonHeader(season: season, formatter: formatter) }
            }
        }
        .readableColumn()
        .task(id: guide.selectedSeasonID) {
            await guide.loadSelectedSeason()
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu("Mark Episodes", systemImage: "checklist") {
                    if case .loaded(let episodes) = guide.selectedState, let season = guide.selectedSeason {
                        let aired = episodes.filter(isReleased).map(\.id)
                        Button("Mark \(season.title) Watched", systemImage: "checkmark.circle") {
                            library.setEpisodes(aired, watched: true, for: show)
                        }
                        .disabled(aired.isEmpty)
                        Button("Mark \(season.title) Unwatched", systemImage: "circle") {
                            library.setEpisodes(episodes.map(\.id), watched: false, for: show)
                        }
                    }
                    Divider()
                    Button("Mark All Watched", systemImage: "checkmark.circle.fill") {
                        library.markAllAiredEpisodesWatched(for: show)
                    }
                }
                .accessibilityIdentifier("markEpisodesMenu")
            }
        }
    }

    private func isReleased(_ episode: GuideEpisode) -> Bool {
        episode.airstamp.map { $0 <= formatter.now } ?? false
    }

    @ViewBuilder
    private var content: some View {
        switch guide.selectedState {
        case .loaded(let episodes) where episodes.isEmpty:
            Text("No episodes announced yet")
                .foregroundStyle(.secondary)
        case .loaded(let episodes):
            let watched = Set(show.watchedEpisodeIDs)
            let progress = library.progress(for: show)
            ForEach(episodes) { episode in
                let isWatched = watched.contains(episode.id)
                let plan = show.watchPlan(forEpisode: episode.id)
                GuideEpisodeRow(
                    episode: episode,
                    formatter: formatter,
                    isWatched: isWatched,
                    isReleased: isReleased(episode),
                    isSpoiler: SpoilerPolicy.hidesDetails(
                        of: episode.id,
                        in: progress,
                        isEnabled: preferences.display.hidesSpoilers
                    ),
                    plannedFor: plan?.date,
                    toggle: { library.setEpisode(episode.id, watched: !isWatched, for: show) }
                )
                .contextMenu {
                    if let scheduled = episode.scheduled, let planEpisode {
                        Button(plan == nil ? "Plan to Watch…" : "Edit Plan…", systemImage: "calendar.badge.clock") {
                            planEpisode(show: show, episode: scheduled, plan: plan)
                        }
                    }
                    if isReleased(episode) {
                        Button("Mark Watched Up to Here", systemImage: "checkmark.circle.fill") {
                            library.markWatched(through: episode.id, for: show)
                        }
                    }
                    Button(
                        isWatched ? "Mark Unwatched" : "Mark Watched",
                        systemImage: isWatched ? "circle" : "checkmark.circle"
                    ) {
                        library.setEpisode(episode.id, watched: !isWatched, for: show)
                    }
                    .disabled(!isWatched && !isReleased(episode))
                }
            }
        case .failed(let error):
            VStack(alignment: .leading, spacing: 8) {
                Label(error.localizedDescription, systemImage: "wifi.exclamationmark")
                    .foregroundStyle(.secondary)
                Button("Try Again") {
                    Task { await guide.loadSelectedSeason() }
                }
            }
        case .loading, nil:
            ProgressView()
                .frame(maxWidth: .infinity)
        }
    }
}

/// Seasons as a row of capsules, scrolled so the selected one is visible.
private struct SeasonPicker: View {
    let seasons: [SeasonSummary]
    @Binding var selection: Int?

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(seasons) { season in
                        let isSelected = season.id == selection
                        Button(season.title) { withAnimation(.snappy) { selection = season.id } }
                            .buttonStyle(SeasonButtonStyle(isSelected: isSelected))
                            .accessibilityAddTraits(isSelected ? .isSelected : [])
                            .accessibilityIdentifier("season-\(season.number ?? 0)")
                            .id(season.id)
                    }
                }
                .padding(.vertical, 4)
            }
            .scrollIndicators(.hidden)
            .contentMargins(.horizontal, 16, for: .scrollContent)
            .onAppear { proxy.scrollTo(selection, anchor: .center) }
        }
    }
}

private struct SeasonButtonStyle: ButtonStyle {
    let isSelected: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .foregroundStyle(isSelected ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
            .background(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.fill.tertiary), in: .capsule)
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

/// When the season aired and how many episodes it has.
private struct SeasonHeader: View {
    let season: SeasonSummary
    let formatter: ReleaseFormatter

    var body: some View {
        Text(details)
    }

    private var details: String {
        var parts = [season.title]
        if let premiere = season.premiereDate.flatMap(year(of:)) {
            let end = season.endDate.flatMap(year(of:))
            parts.append(end.map { $0 == premiere ? premiere : "\(premiere)–\($0)" } ?? premiere)
        }
        if let count = season.episodeCount {
            parts.append(String(localized: "\(count) episodes"))
        }
        return parts.joined(separator: " · ")
    }

    private func year(of airdate: String) -> String? {
        airdate.count >= 4 ? String(airdate.prefix(4)) : nil
    }
}

/// One episode: a watched checkmark, title, number, release date and an expandable summary.
private struct GuideEpisodeRow: View {
    let episode: GuideEpisode
    let formatter: ReleaseFormatter
    let isWatched: Bool
    let isReleased: Bool
    /// The title and summary could spoil the show, so they stay hidden until revealed.
    var isSpoiler = false
    var plannedFor: Date?
    let toggle: () -> Void

    @State private var isExpanded = false
    @State private var isRevealed = false

    private var hidesDetails: Bool { isSpoiler && !isRevealed }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Button(action: toggle) {
                Image(systemName: isWatched ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(isWatched ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(.plain)
            .disabled(!isReleased && !isWatched)
            .opacity(!isReleased && !isWatched ? 0.4 : 1)
            .accessibilityLabel(Text(isWatched ? "Watched" : "Not watched"))
            .accessibilityHint(Text(isWatched ? "Marks the episode unwatched" : "Marks the episode watched"))
            .accessibilityIdentifier("episodeCheck-\(episode.id)")
            .sensoryFeedback(.selection, trigger: isWatched)

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(isUpcoming || isWatched ? .secondary : .primary)
                Text(details)
                    .font(.subheadline)
                    .foregroundStyle(isUpcoming ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                if let plannedFor, !isWatched {
                    Label(
                        "Planned \(plannedFor.formatted(.dateTime.weekday().month().day().hour().minute()))",
                        systemImage: "calendar.badge.clock"
                    )
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tint)
                }
                if hidesDetails {
                    Label("Hidden to avoid spoilers. Tap to show.", systemImage: "eye.slash")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("spoilerHint-\(episode.id)")
                } else if let summary = episode.summary {
                    Text(summary)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .lineLimit(isExpanded ? nil : 2)
                }
            }
            .contentShape(.rect)
            .onTapGesture {
                if hidesDetails {
                    withAnimation(.snappy) { isRevealed = true }
                    return
                }
                guard episode.summary != nil else { return }
                withAnimation(.snappy) { isExpanded.toggle() }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(episode.summary == nil ? [] : .isButton)
            .accessibilityHint(episode.summary == nil ? Text(verbatim: "") : Text("Shows the full summary"))
        }
        .padding(.vertical, 2)
    }

    private var isUpcoming: Bool {
        guard let scheduled = episode.scheduled else { return true }
        return formatter.schedule.window(for: scheduled) != .unscheduled
            && scheduled.releaseDay(in: formatter.calendar) >= formatter.calendar.startOfDay(for: formatter.now)
    }

    private var title: String {
        if hidesDetails {
            return episode.number.map { String(localized: "Episode \($0)") } ?? String(localized: "Special")
        }
        return episode.name.isEmpty ? String(localized: "To Be Announced") : episode.name
    }

    /// "E5 · Sep 1, 2026 · 50 min"
    private var details: String {
        var parts = [episode.shortCode]
        if let scheduled = episode.scheduled { parts.append(formatter.compactRelease(for: scheduled)) }
        if let runtime = episode.runtimeMinutes { parts.append(String(localized: "\(runtime) min")) }
        return parts.joined(separator: " · ")
    }
}
