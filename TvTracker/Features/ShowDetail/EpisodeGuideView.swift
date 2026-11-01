import SwiftUI
import TrackerKit

/// Every season of a show and its episodes, including finished shows.
struct EpisodeGuideView: View {
    let show: TrackedShow

    @Environment(\.showCatalog) private var catalog
    @State private var guide: EpisodeGuide?

    var body: some View {
        Group {
            if let guide {
                GuideList(guide: guide, formatter: ReleaseFormatter())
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
                preferredSeason: show.nextEpisode?.season ?? show.previousEpisode?.season
            )
        }
    }
}

private struct GuideList: View {
    @Bindable var guide: EpisodeGuide
    let formatter: ReleaseFormatter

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
        .task(id: guide.selectedSeasonID) {
            await guide.loadSelectedSeason()
        }
    }

    @ViewBuilder
    private var content: some View {
        switch guide.selectedState {
        case .loaded(let episodes) where episodes.isEmpty:
            Text("No episodes announced yet")
                .foregroundStyle(.secondary)
        case .loaded(let episodes):
            ForEach(episodes) { episode in
                GuideEpisodeRow(episode: episode, formatter: formatter)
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

/// One episode: number, title, release date and an expandable summary.
private struct GuideEpisodeRow: View {
    let episode: GuideEpisode
    let formatter: ReleaseFormatter

    @State private var isExpanded = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(episode.shortCode)
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(minWidth: 32, alignment: .leading)
            VStack(alignment: .leading, spacing: 4) {
                Text(episode.name.isEmpty ? String(localized: "To Be Announced") : episode.name)
                    .font(.headline)
                    .foregroundStyle(isUpcoming ? .secondary : .primary)
                if let release {
                    Text(release)
                        .font(.subheadline)
                        .foregroundStyle(isUpcoming ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                }
                if let summary = episode.summary {
                    Text(summary)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .lineLimit(isExpanded ? nil : 2)
                }
            }
        }
        .padding(.vertical, 2)
        .contentShape(.rect)
        .onTapGesture {
            guard episode.summary != nil else { return }
            withAnimation(.snappy) { isExpanded.toggle() }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(episode.summary == nil ? [] : .isButton)
        .accessibilityHint(episode.summary == nil ? Text(verbatim: "") : Text("Shows the full summary"))
    }

    private var isUpcoming: Bool {
        guard let scheduled = episode.scheduled else { return true }
        return formatter.schedule.window(for: scheduled) != .unscheduled
            && scheduled.releaseDay(in: formatter.calendar) >= formatter.calendar.startOfDay(for: formatter.now)
    }

    private var release: String? {
        guard let scheduled = episode.scheduled else { return nil }
        var parts = [formatter.compactRelease(for: scheduled)]
        if let runtime = episode.runtimeMinutes {
            parts.append(String(localized: "\(runtime) min"))
        }
        return parts.joined(separator: " · ")
    }
}
