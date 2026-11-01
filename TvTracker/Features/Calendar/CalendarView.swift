import SwiftData
import SwiftUI
import TrackerKit

/// Month, week and day views of upcoming episodes for the shows being watched.
struct CalendarView: View {
    var findShows: () -> Void

    @Query(filter: TrackedShow.predicate(for: .watching), sort: \TrackedShow.name)
    private var shows: [TrackedShow]
    @State private var scope = EpisodeCalendar.Scope.month
    @State private var selectedDay = Calendar.autoupdatingCurrent.startOfDay(for: .now)

    var body: some View {
        NavigationStack {
            Group {
                if shows.isEmpty {
                    ContentUnavailableView {
                        Label("Nothing Scheduled", systemImage: "calendar")
                    } description: {
                        Text("Add the shows you're watching to see their episodes by month, week or day.")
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
            }
            .settingsToolbarItem()
            .navigationDestination(for: TrackedShow.self) { show in
                ShowDetailView(show: show)
            }
        }
    }

    private func calendarList(formatter: ReleaseFormatter) -> some View {
        let episodeCalendar = EpisodeCalendar(calendar: formatter.calendar)
        let today = formatter.calendar.startOfDay(for: formatter.now)
        let interval = episodeCalendar.interval(containing: selectedDay, scope: scope)
        let occurrences = episodeCalendar.occurrences(
            of: shows,
            episodes: \.knownEpisodes,
            name: \.name,
            in: interval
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
                        markers: markers(for: occurrences),
                        select: { day in withAnimation(.snappy) { selectedDay = day } }
                    )
                    .gesture(swipeToChangePeriod(calendar: episodeCalendar))
                }
                daySection(
                    occurrences[selectedDay] ?? [],
                    title: formatter.title(forPeriodContaining: selectedDay, scope: .day),
                    formatter: formatter
                )
            case .week:
                Section {
                    WeekStripView(
                        days: episodeCalendar.days(in: interval),
                        selectedDay: selectedDay,
                        today: today,
                        markers: markers(for: occurrences),
                        select: { day in
                            withAnimation {
                                selectedDay = day
                                scope = .day
                            }
                        }
                    )
                    .gesture(swipeToChangePeriod(calendar: episodeCalendar))
                }
                let days = episodeCalendar.days(in: interval).filter { occurrences[$0]?.isEmpty == false }
                if days.isEmpty {
                    EmptyPeriodRow(text: "No episodes this week")
                }
                ForEach(days, id: \.self) { day in
                    daySection(
                        occurrences[day] ?? [],
                        title: formatter.title(forPeriodContaining: day, scope: .day),
                        formatter: formatter
                    )
                }
            case .day:
                daySection(occurrences[selectedDay] ?? [], title: nil, formatter: formatter)
                    .gesture(swipeToChangePeriod(calendar: episodeCalendar))
            }
        }
        .listSectionSpacing(.compact)
    }

    @ViewBuilder
    private func daySection(
        _ occurrences: [EpisodeOccurrence<TrackedShow>],
        title: String?,
        formatter: ReleaseFormatter
    ) -> some View {
        Section {
            if occurrences.isEmpty {
                EmptyPeriodRow(text: "No episodes")
            }
            ForEach(occurrences) { occurrence in
                NavigationLink(value: occurrence.item) {
                    CalendarEpisodeRow(
                        show: occurrence.item,
                        episode: occurrence.episode,
                        formatter: formatter,
                        isWatched: occurrence.item.watchedEpisodeIDs.contains(occurrence.episode.id)
                    )
                }
                .showStatusActions(for: occurrence.item, episode: occurrence.episode)
            }
        } header: {
            if let title { Text(title) }
        }
    }

    private func markers(for occurrences: [Date: [EpisodeOccurrence<TrackedShow>]]) -> [Date: [Color]] {
        occurrences.mapValues { dayOccurrences in
            dayOccurrences.map { PlatformPalette.color(for: $0.item.displayPlatformName ?? "") }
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
