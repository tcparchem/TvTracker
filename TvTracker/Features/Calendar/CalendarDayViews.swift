import SwiftUI
import TrackerKit

/// A month of days in a 7-column grid, with a colored dot per episode.
struct MonthGridView: View {
    let calendar: EpisodeCalendar
    let month: Date
    let selectedDay: Date
    let today: Date
    let markers: [Date: [DayMarker]]
    let select: (Date) -> Void

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: 7)

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 0) {
                ForEach(Array(weekdaySymbols.enumerated()), id: \.offset) { _, symbol in
                    Text(symbol)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                }
            }
            .accessibilityHidden(true)
            LazyVGrid(columns: columns, spacing: 2) {
                ForEach(Array(calendar.monthGrid(containing: month).enumerated()), id: \.offset) { _, day in
                    if let day {
                        DayCell(
                            day: day,
                            label: Text(day, format: .dateTime.day()),
                            isSelected: day == selectedDay,
                            isToday: day == today,
                            markers: markers[day] ?? [],
                            select: select
                        )
                    } else {
                        Color.clear.frame(height: DayCell.height)
                    }
                }
            }
        }
        .padding(.vertical, 6)
    }

    private var weekdaySymbols: [String] {
        var symbolsCalendar = calendar.calendar
        symbolsCalendar.locale = .autoupdatingCurrent
        return calendar.orderedWeekdaySymbols(symbolsCalendar.veryShortStandaloneWeekdaySymbols)
    }
}

/// One week of days in a row, with weekday names above the dates.
struct WeekStripView: View {
    let days: [Date]
    let selectedDay: Date
    let today: Date
    let markers: [Date: [DayMarker]]
    let select: (Date) -> Void

    var body: some View {
        HStack(spacing: 0) {
            ForEach(days, id: \.self) { day in
                VStack(spacing: 4) {
                    Text(day, format: .dateTime.weekday(.abbreviated))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .textCase(.uppercase)
                        .accessibilityHidden(true)
                    DayCell(
                        day: day,
                        label: Text(day, format: .dateTime.day()),
                        isSelected: day == selectedDay,
                        isToday: day == today,
                        markers: markers[day] ?? [],
                        select: select
                    )
                }
            }
        }
        .padding(.vertical, 6)
    }
}

/// One mark under a calendar day: a release (dot) or a plan (ring), in the platform's color.
struct DayMarker {
    var color: Color
    var isPlan: Bool
}

/// A selectable date with up to three marks underneath.
struct DayCell: View {
    static let height: CGFloat = 46

    let day: Date
    let label: Text
    let isSelected: Bool
    let isToday: Bool
    let markers: [DayMarker]
    let select: (Date) -> Void

    var body: some View {
        Button {
            select(day)
        } label: {
            VStack(spacing: 3) {
                label
                    .font(.callout.weight(isToday || isSelected ? .semibold : .regular))
                    .monospacedDigit()
                    .foregroundStyle(numberStyle)
                    .frame(width: 34, height: 34)
                    .background {
                        if isSelected {
                            Circle().fill(isToday ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                        }
                    }
                HStack(spacing: 3) {
                    ForEach(Array(markers.prefix(3).enumerated()), id: \.offset) { _, marker in
                        // Releases are dots; the user's plans are rings.
                        if marker.isPlan {
                            Circle().strokeBorder(marker.color, lineWidth: 1.5).frame(width: 6, height: 6)
                        } else {
                            Circle().fill(marker.color).frame(width: 5, height: 5)
                        }
                    }
                }
                .frame(height: 6)
            }
            .frame(maxWidth: .infinity, minHeight: Self.height)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var numberStyle: AnyShapeStyle {
        // White on the accent circle; on the primary-colored circle, the inverse of primary.
        if isSelected { return AnyShapeStyle(isToday ? Color.white : Color(uiColor: .systemBackground)) }
        if isToday { return AnyShapeStyle(.tint) }
        return AnyShapeStyle(.primary)
    }

    private var accessibilityLabel: Text {
        let date = Text(day, format: .dateTime.weekday(.wide).month(.wide).day())
        let plans = markers.count(where: \.isPlan)
        let releases = markers.count - plans
        return switch (releases, plans) {
        case (0, 0): date
        case (_, 0): Text("\(date), \(releases) new episodes")
        case (0, _): Text("\(date), \(plans) planned")
        default: Text("\(date), \(releases) new episodes, \(plans) planned")
        }
    }
}

/// An episode in the calendar: when it's out, which show and where to watch it.
struct CalendarEpisodeRow: View {
    let show: TrackedShow
    let episode: Episode
    let formatter: ReleaseFormatter
    var isWatched = false

    @ScaledMetric(relativeTo: .headline) private var posterWidth: CGFloat = 36

    var body: some View {
        HStack(spacing: 12) {
            PosterView(url: show.thumbnailURL, width: posterWidth)
            VStack(alignment: .leading, spacing: 3) {
                Text(show.name)
                    .font(.headline)
                    .lineLimit(1)
                Text(episodeTitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                if let platform = show.displayPlatformName {
                    PlatformBadge(name: platform)
                }
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 4) {
                Text(formatter.timeOfDay(for: episode) ?? String(localized: "All Day"))
                    .font(.subheadline.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                if isWatched {
                    Label("Watched", systemImage: "checkmark.circle.fill")
                        .labelStyle(.iconOnly)
                        .foregroundStyle(.tint)
                }
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    private var episodeTitle: String {
        [episode.code, episode.name.isEmpty ? nil : episode.name].compactMap(\.self).joined(separator: " · ")
    }
}

/// The user's plan to watch an episode: their time, the show and the episode.
struct CalendarPlanRow: View {
    let show: TrackedShow
    let plan: WatchPlan
    let isWatched: Bool

    @ScaledMetric(relativeTo: .headline) private var posterWidth: CGFloat = 36

    var body: some View {
        HStack(spacing: 12) {
            PosterView(url: show.thumbnailURL, width: posterWidth)
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: "calendar.badge.clock")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(3)
                        .background(.tint, in: .circle)
                        .offset(x: 6, y: 6)
                }
            VStack(alignment: .leading, spacing: 3) {
                Text(show.name)
                    .font(.headline)
                    .lineLimit(1)
                Text(
                    [plan.code, plan.episodeName.isEmpty ? nil : plan.episodeName].compactMap(\.self).joined(
                        separator: " · ")
                )
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                Text(isWatched ? "Watched" : "Planned")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tint)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 4) {
                Text(plan.date, format: .dateTime.hour().minute())
                    .font(.subheadline.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(.tint)
                if isWatched {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.tint)
                        .accessibilityHidden(true)
                }
            }
        }
        .padding(.vertical, 2)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityHint(Text("Edits the plan"))
        .accessibilityIdentifier("plan-\(show.showID)-\(plan.episodeID)")
    }
}
