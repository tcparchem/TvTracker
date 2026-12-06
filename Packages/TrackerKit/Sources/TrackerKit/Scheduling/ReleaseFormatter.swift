import Foundation

/// Produces the user-facing text for release dates and weekly schedules.
public struct ReleaseFormatter: Sendable {
    public var calendar: Calendar
    public var locale: Locale
    public var now: Date

    public init(calendar: Calendar = .autoupdatingCurrent, locale: Locale = .autoupdatingCurrent, now: Date = .now) {
        self.calendar = calendar
        self.locale = locale
        self.now = now
    }

    public var schedule: ReleaseSchedule { ReleaseSchedule(calendar: calendar, now: now) }

    /// A section heading such as "Today" or "Thursday".
    public func title(for window: ReleaseWindow) -> String {
        switch window {
        case .today: String(localized: "Today", bundle: .module, locale: locale)
        case .tomorrow: String(localized: "Tomorrow", bundle: .module, locale: locale)
        case .thisWeek(let day): day.formatted(dateStyle.weekday(.wide))
        case .later: String(localized: "Later", bundle: .module, locale: locale)
        case .unscheduled: String(localized: "No Upcoming Episodes", bundle: .module, locale: locale)
        }
    }

    /// A compact release time for a list row, assuming the row sits under `title(for:)`.
    ///
    /// Returns the time for episodes in the coming week (the section names the day), the date for
    /// episodes further out, and `nil` when the time isn't known.
    public func shortRelease(for episode: Episode) -> String? {
        switch schedule.window(for: episode) {
        case .today, .tomorrow, .thisWeek:
            episode.hasAirtime ? episode.airstamp.formatted(timeStyle) : nil
        case .later:
            episode.releaseDay(in: calendar).formatted(dateStyle.month(.abbreviated).day())
        case .unscheduled:
            nil
        }
    }

    /// The full release moment, such as "Thursday, November 5 at 9:00 PM".
    public func fullRelease(for episode: Episode) -> String {
        let day = episode.releaseDay(in: calendar)
        var style = dateStyle.weekday(.wide).month(.wide).day()
        if !calendar.isDate(day, equalTo: now, toGranularity: .year) { style = style.year() }
        let date = day.formatted(style)
        guard episode.hasAirtime else { return date }
        let time = episode.airstamp.formatted(timeStyle)
        return String(localized: "\(date) at \(time)", bundle: .module, locale: locale)
    }

    /// How far away the release is, such as "Today", "Tomorrow", or "in 5 days".
    public func relativeRelease(for episode: Episode) -> String {
        let today = calendar.startOfDay(for: now)
        let days = calendar.dateComponents([.day], from: today, to: episode.releaseDay(in: calendar)).day ?? 0
        switch days {
        case 0: return String(localized: "Today", bundle: .module, locale: locale)
        case 1: return String(localized: "Tomorrow", bundle: .module, locale: locale)
        case -1: return String(localized: "Yesterday", bundle: .module, locale: locale)
        default:
            // Formats the whole-day offset so the result doesn't depend on the time of day.
            let formatter = RelativeDateTimeFormatter()
            formatter.locale = locale
            formatter.calendar = calendar
            formatter.dateTimeStyle = .numeric
            formatter.unitsStyle = .full
            formatter.formattingContext = .middleOfSentence
            return formatter.localizedString(from: DateComponents(day: days))
        }
    }

    /// The weekly slot in local time, such as "Thursdays at 6:00 PM" or "Mon – Fri".
    public func description(of slot: AiringSlot) -> String? {
        let local = slot.localized(to: calendar, referenceDate: now)
        guard !local.weekdays.isEmpty else { return nil }
        let days = weekdayList(local.weekdays)
        guard let time = local.time,
            let date = calendar.date(
                from: DateComponents(year: 2000, month: 1, day: 1, hour: time.hour, minute: time.minute))
        else {
            return days
        }
        let formatted = date.formatted(timeStyle)
        return String(localized: "\(days) at \(formatted)", bundle: .module, locale: locale)
    }

    /// The release time on its own, such as "9:00 PM", or `nil` for date-only releases.
    public func timeOfDay(for episode: Episode) -> String? {
        episode.hasAirtime ? episode.airstamp.formatted(timeStyle) : nil
    }

    /// A compact release date for lists of many episodes, such as "Sep 1, 2026", with the time
    /// added for upcoming episodes, such as "Nov 5, 2026 at 9:00 PM".
    public func compactRelease(for episode: Episode) -> String {
        let date = episode.releaseDay(in: calendar).formatted(dateStyle.month(.abbreviated).day().year())
        guard episode.hasAirtime, episode.airstamp > now else { return date }
        let time = episode.airstamp.formatted(timeStyle)
        return String(localized: "\(date) at \(time)", bundle: .module, locale: locale)
    }

    /// When the user finished a show, such as "Nov 1", with the year for earlier years.
    public func finishDate(_ date: Date) -> String {
        var style = dateStyle.month(.abbreviated).day()
        if !calendar.isDate(date, equalTo: now, toGranularity: .year) { style = style.year() }
        return date.formatted(style)
    }

    /// A heading for a calendar period: "November 2026", "Nov 1 – 7, 2026" or "Sunday, November 1".
    public func title(forPeriodContaining date: Date, scope: EpisodeCalendar.Scope) -> String {
        switch scope {
        case .month:
            return date.formatted(dateStyle.month(.wide).year())
        case .week:
            let interval = EpisodeCalendar(calendar: calendar).interval(containing: date, scope: .week)
            let lastDay = interval.end.addingTimeInterval(-1)
            var style = Date.IntervalFormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
                .month(.abbreviated).day()
            if !calendar.isDate(interval.start, equalTo: now, toGranularity: .year)
                || !calendar.isDate(lastDay, equalTo: now, toGranularity: .year)
            {
                style = style.year()
            }
            return (interval.start..<lastDay).formatted(style)
        case .day:
            var style = dateStyle.weekday(.wide).month(.wide).day()
            if !calendar.isDate(date, equalTo: now, toGranularity: .year) { style = style.year() }
            return date.formatted(style)
        }
    }

    // MARK: - Helpers

    private var dateStyle: Date.FormatStyle {
        Date.FormatStyle(
            date: .omitted, time: .omitted, locale: locale, calendar: calendar, timeZone: calendar.timeZone)
    }

    private var timeStyle: Date.FormatStyle {
        dateStyle.hour().minute()
    }

    private func weekdayList(_ weekdays: [Int]) -> String {
        var symbolsCalendar = calendar
        symbolsCalendar.locale = locale
        // Order from the locale's first weekday so "Mon – Fri" reads naturally.
        let ordered = weekdays.sorted { position(of: $0) < position(of: $1) }
        if ordered.count == 1 {
            return symbolsCalendar.weekdaySymbols[ordered[0] - 1].pluralWeekday(locale: locale)
        }
        let positions = ordered.map(position(of:))
        let isContiguous = zip(positions, positions.dropFirst()).allSatisfy { $1 == $0 + 1 }
        let short = symbolsCalendar.shortWeekdaySymbols
        if isContiguous, ordered.count >= 3, let first = ordered.first, let last = ordered.last {
            return "\(short[first - 1]) – \(short[last - 1])"
        }
        return ordered.map { short[$0 - 1] }.formatted(.list(type: .and).locale(locale))
    }

    private func position(of weekday: Int) -> Int {
        (weekday - calendar.firstWeekday + 7) % 7
    }
}

private extension String {
    /// "Thursday" becomes "Thursdays" in English; other languages keep the weekday name.
    func pluralWeekday(locale: Locale) -> String {
        locale.language.languageCode == .english ? self + "s" : self
    }
}
