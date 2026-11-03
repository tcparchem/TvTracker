import SwiftData
import SwiftUI
import TrackerKit

/// Month, week and day views of episode releases for the shows being watched, and of the user's
/// own plans to watch episodes. Toggle chips show either or both.
struct CalendarView: View {
    var findShows: () -> Void

    @Environment(ShowLibrary.self) private var library
    @Environment(PreferencesStore.self) private var preferences
    @Environment(\.planEpisode) private var planEpisode
    @Query(sort: \TrackedShow.name) private var shows: [TrackedShow]
    @State private var scope = EpisodeCalendar.Scope.month
    @State private var selectedDay = Calendar.autoupdatingCurrent.startOfDay(for: .now)
    @AppStorage("calendar.showsReleases") private var showsReleases = true
    @AppStorage("calendar.showsPlans") private var showsPlans = true

    var body: some View {
        NavigationStack {
            Group {
                if shows.isEmpty {
                    ContentUnavailableView {
                        Label("Nothing Scheduled", systemImage: "calendar")
                    } description: {
                        Text("Add shows to see their new episodes and to plan when you'll watch them.")
                    } actions: {
                        Button("Find Shows", action: findShows)
                            .buttonStyle(.glassProminent)
                    }
                } else {
                    // Re-evaluated every minute so "today" rolls over at midnight.
                    TimelineView(.everyMinute) { context in
                        calendarList(formatter: ReleaseFormatter(now: context.date))
                    }
                }
            }
            .navigationTitle("Calendar")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Today") {
                        withAnimation { selectedDay = Calendar.autoupdatingCurrent.startOfDay(for: .now) }
                    }
                    .accessibilityIdentifier("todayButton")
                }
                if !shows.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Plan to Watch", systemImage: "plus") {
                            planEpisode?(date: selectedDay)
                        }
                        .accessibilityIdentifier("planButton")
                    }
                }
            }
            .settingsToolbarItem()
            .navigationDestination(for: TrackedShow.self) { show in
                ShowDetailView(show: show)
            }
        }
    }

    private var kinds: Set<CalendarEntry<TrackedShow>.Kind> {
        var kinds: Set<CalendarEntry<TrackedShow>.Kind> = []
        if showsReleases { kinds.insert(.release) }
        if showsPlans { kinds.insert(.plan) }
        return kinds
    }

    private func calendarList(formatter: ReleaseFormatter) -> some View {
        let episodeCalendar = EpisodeCalendar(calendar: formatter.calendar)
        let today = formatter.calendar.startOfDay(for: formatter.now)
        let interval = episodeCalendar.interval(containing: selectedDay, scope: scope)
        let entries = episodeCalendar.entries(
            of: shows,
            // Releases only for shows being watched; plans for any show.
            episodes: { $0.watchStatus == .watching ? $0.knownEpisodes : [] },
            plans: \.watchPlans,
            name: \.name,
            in: interval,
            kinds: kinds
        )

        return List {
            Section {
                Picker("View", selection: $scope.animation()) {
                    Text("Month").tag(EpisodeCalendar.Scope.month)
                    Text("Week").tag(EpisodeCalendar.Scope.week)
                    Text("Day").tag(EpisodeCalendar.Scope.day)
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("calendarScopePicker")

                EntryFilter(showsReleases: $showsReleases, showsPlans: $showsPlans)

                PeriodHeader(
                    title: formatter.title(forPeriodContaining: selectedDay, scope: scope),
                    previous: { step(by: -1, calendar: episodeCalendar) },
                    next: { step(by: 1, calendar: episodeCalendar) }
                )
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
            .listRowSeparator(.hidden)

            switch scope {
            case .month:
                Section {
                    MonthGridView(
                        calendar: episodeCalendar,
                        month: selectedDay,
                        selectedDay: selectedDay,
                        today: today,
                        markers: markers(for: entries),
                        select: { day in withAnimation(.snappy) { selectedDay = day } }
                    )
                    .gesture(swipeToChangePeriod(calendar: episodeCalendar))
                }
                daySection(
                    entries[selectedDay] ?? [],
                    title: formatter.title(forPeriodContaining: selectedDay, scope: .day),
                    formatter: formatter
                )
            case .week:
                Section {
                    WeekStripView(
                        days: episodeCalendar.days(in: interval),
                        selectedDay: selectedDay,
                        today: today,
                        markers: markers(for: entries),
                        select: { day in
                            withAnimation {
                                selectedDay = day
                                scope = .day
                            }
                        }
                    )
                    .gesture(swipeToChangePeriod(calendar: episodeCalendar))
                }
                let days = episodeCalendar.days(in: interval).filter { entries[$0]?.isEmpty == false }
                if days.isEmpty {
                    EmptyPeriodRow(text: "Nothing this week")
                }
                ForEach(days, id: \.self) { day in
                    daySection(
                        entries[day] ?? [],
                        title: formatter.title(forPeriodContaining: day, scope: .day),
                        formatter: formatter
                    )
                }
            case .day:
                daySection(entries[selectedDay] ?? [], title: nil, formatter: formatter)
                    .gesture(swipeToChangePeriod(calendar: episodeCalendar))
            }
        }
        .readableColumn()
        .listSectionSpacing(.compact)
    }

    @ViewBuilder
    private func daySection(
        _ entries: [CalendarEntry<TrackedShow>],
        title: String?,
        formatter: ReleaseFormatter
    ) -> some View {
        Section {
            if entries.isEmpty {
                EmptyPeriodRow(text: "Nothing scheduled")
            }
            ForEach(entries) { entry in
                let isWatched = entry.episodeID.map(entry.item.watchedEpisodeIDs.contains) ?? false
                let hidesTitle =
                    entry.episodeID.map {
                        library.hidesSpoilers(of: $0, in: entry.item, preferences: preferences)
                    } ?? false
                switch entry.kind {
                case .release:
                    if let episode = entry.episode {
                        NavigationLink(value: entry.item) {
                            CalendarEpisodeRow(
                                show: entry.item,
                                episode: episode,
                                formatter: formatter,
                                isWatched: isWatched,
                                hidesTitle: hidesTitle
                            )
                        }
                        .showStatusActions(for: entry.item, episode: episode)
                    }
                case .plan:
                    if let plan = entry.plan {
                        Button {
                            planEpisode?(show: entry.item, episode: entry.episode, plan: plan)
                        } label: {
                            CalendarPlanRow(show: entry.item, plan: plan, isWatched: isWatched, hidesTitle: hidesTitle)
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button(
                                isWatched
                                    ? "Mark \(plan.code ?? "Episode") Unwatched"
                                    : "Mark \(plan.code ?? "Episode") Watched",
                                systemImage: isWatched ? "circle" : "checkmark.circle"
                            ) {
                                library.setEpisode(plan.episodeID, watched: !isWatched, for: entry.item)
                            }
                            Button("Edit Plan", systemImage: "calendar.badge.clock") {
                                planEpisode?(show: entry.item, episode: entry.episode, plan: plan)
                            }
                            Button("Remove Plan", systemImage: "trash", role: .destructive) {
                                library.removePlan(plan.id, for: entry.item)
                            }
                        }
                    }
                }
            }
        } header: {
            if let title { Text(title) }
        }
    }

    private func markers(for entries: [Date: [CalendarEntry<TrackedShow>]]) -> [Date: [DayMarker]] {
        entries.mapValues { dayEntries in
            dayEntries.map { entry in
                DayMarker(
                    color: PlatformPalette.color(for: entry.item.displayPlatformName ?? ""),
                    isPlan: entry.kind == .plan
                )
            }
        }
    }

    private func step(by periods: Int, calendar: EpisodeCalendar) {
        withAnimation(.snappy) {
            selectedDay = calendar.calendar.startOfDay(
                for: calendar.date(byAdding: periods, of: scope, to: selectedDay)
            )
        }
    }

    private func swipeToChangePeriod(calendar: EpisodeCalendar) -> some Gesture {
        DragGesture(minimumDistance: 30)
            .onEnded { value in
                let horizontal = value.translation.width
                guard abs(horizontal) > 60, abs(horizontal) > abs(value.translation.height) * 1.5 else { return }
                step(by: horizontal < 0 ? 1 : -1, calendar: calendar)
            }
    }
}

/// Two chips that show or hide releases and plans. At least one stays on.
private struct EntryFilter: View {
    @Binding var showsReleases: Bool
    @Binding var showsPlans: Bool

    var body: some View {
        HStack(spacing: 8) {
            FilterChip(title: "Releases", systemImage: "tv", isOn: $showsReleases, canTurnOff: showsPlans)
                .accessibilityIdentifier("releasesFilter")
            FilterChip(
                title: "My Plans", systemImage: "calendar.badge.clock", isOn: $showsPlans, canTurnOff: showsReleases
            )
            .accessibilityIdentifier("plansFilter")
            Spacer()
        }
    }
}

private struct FilterChip: View {
    let title: LocalizedStringKey
    let systemImage: String
    @Binding var isOn: Bool
    let canTurnOff: Bool

    var body: some View {
        Button {
            guard !isOn || canTurnOff else { return }
            withAnimation(.snappy) { isOn.toggle() }
        } label: {
            Label(title, systemImage: isOn ? systemImage : "circle.dashed")
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .foregroundStyle(isOn ? AnyShapeStyle(.white) : AnyShapeStyle(.secondary))
                .background(isOn ? AnyShapeStyle(.tint) : AnyShapeStyle(.fill.tertiary), in: .capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityHint(Text(isOn ? "Hides these from the calendar" : "Shows these on the calendar"))
    }
}

/// The period title with buttons to move to the previous and next period.
private struct PeriodHeader: View {
    let title: String
    let previous: () -> Void
    let next: () -> Void

    var body: some View {
        HStack {
            Button("Previous", systemImage: "chevron.left", action: previous)
                .accessibilityIdentifier("previousPeriodButton")
            Spacer()
            Text(title)
                .font(.headline)
                .contentTransition(.numericText())
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("periodTitle")
            Spacer()
            Button("Next", systemImage: "chevron.right", action: next)
                .accessibilityIdentifier("nextPeriodButton")
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
    }
}

private struct EmptyPeriodRow: View {
    let text: LocalizedStringKey

    var body: some View {
        Text(text)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .center)
    }
}

#Preview(traits: .sampleLibrary) {
    CalendarView(findShows: {})
}
