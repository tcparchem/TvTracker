import Foundation

/// The spoken and shown answers for Siri and Shortcuts. Pure, so the wording is easy to test.
public struct IntentAnswers: Sendable {
    public var calendar: Calendar
    public var locale: Locale
    public var now: Date

    public init(calendar: Calendar = .autoupdatingCurrent, locale: Locale = .autoupdatingCurrent, now: Date = .now) {
        self.calendar = calendar
        self.locale = locale
        self.now = now
    }

    /// One thing happening today: a new episode or the user's plan.
    public struct TonightItem: Sendable, Equatable {
        public enum Kind: Sendable { case release, plan }

        public var kind: Kind
        public var showName: String
        public var code: String?
        public var platform: String?
        /// `nil` for releases without a set time.
        public var time: Date?

        public init(kind: Kind, showName: String, code: String?, platform: String?, time: Date?) {
            self.kind = kind
            self.showName = showName
            self.code = code
            self.platform = platform
            self.time = time
        }
    }

    /// Today's releases and plans that aren't watched yet, in time order.
    public func tonightItems<Item>(
        for items: [Item],
        releases: (Item) -> [Episode],
        plans: (Item) -> [WatchPlan],
        watchedIDs: (Item) -> Set<Int>,
        name: (Item) -> String,
        platform: (Item) -> String?
    ) -> [TonightItem] {
        let episodeCalendar = EpisodeCalendar(calendar: calendar)
        let today = episodeCalendar.interval(containing: now, scope: .day)
        let entries = episodeCalendar.entries(of: items, episodes: releases, plans: plans, name: name, in: today)
        return entries.values.joined()
            .sorted { ($0.hasTime ? $0.time : today.start) < ($1.hasTime ? $1.time : today.start) }
            .filter { entry in entry.episodeID.map { !watchedIDs(entry.item).contains($0) } ?? true }
            .map { entry in
                TonightItem(
                    kind: entry.kind == .plan ? .plan : .release,
                    showName: name(entry.item),
                    code: entry.plan?.code ?? entry.episode?.code,
                    platform: platform(entry.item),
                    time: entry.hasTime ? entry.time : nil
                )
            }
    }

    /// "Tonight: Severance S2 E4 at 9:00 PM on Apple TV. You planned to watch Glass Orchard S2 E4 at 8:00 PM."
    public func tonight(_ items: [TonightItem]) -> String {
        guard !items.isEmpty else {
            return String(
                localized: "Nothing new is on today, and you have nothing planned.", bundle: .module, locale: locale)
        }
        let releases = items.filter { $0.kind == .release }.map(describe)
        let plans = items.filter { $0.kind == .plan }.map(describe)
        var sentences: [String] = []
        if !releases.isEmpty {
            let list = releases.formatted(.list(type: .and).locale(locale))
            sentences.append(String(localized: "New today: \(list).", bundle: .module, locale: locale))
        }
        if !plans.isEmpty {
            let list = plans.formatted(.list(type: .and).locale(locale))
            sentences.append(String(localized: "You planned to watch \(list).", bundle: .module, locale: locale))
        }
        return sentences.joined(separator: " ")
    }

    /// The next episode to watch, or when the next one comes out.
    public func nextEpisode(of showName: String, progress: WatchProgress, episodeName: (Episode) -> String?) -> String {
        if let next = progress.nextAiredUp {
            let title = [next.code, episodeName(next)].compactMap(\.self).joined(separator: ", ")
            return String(localized: "Next up in \(showName): \(title).", bundle: .module, locale: locale)
        }
        if let upcoming = progress.nextUp {
            let release = ReleaseFormatter(calendar: calendar, locale: locale, now: now).fullRelease(for: upcoming)
            return String(
                localized:
                    "You're caught up on \(showName). \(upcoming.code ?? "The next episode") comes out \(release).",
                bundle: .module,
                locale: locale
            )
        }
        if progress.hasStarted {
            return String(localized: "You've watched every episode of \(showName).", bundle: .module, locale: locale)
        }
        return String(localized: "There are no episodes of \(showName) to watch yet.", bundle: .module, locale: locale)
    }

    /// The answer after marking the next episode watched.
    public func markedWatched(_ episode: Episode?, of showName: String, nowNext: Episode?) -> String {
        guard let episode else {
            return String(localized: "You're already caught up on \(showName).", bundle: .module, locale: locale)
        }
        let marked = String(
            localized: "Marked \(showName) \(episode.code ?? "") watched.",
            bundle: .module,
            locale: locale
        )
        guard let code = nowNext?.code else { return marked }
        return marked + " " + String(localized: "Next up: \(code).", bundle: .module, locale: locale)
    }

    private func describe(_ item: TonightItem) -> String {
        var text = [item.showName, item.code].compactMap(\.self).joined(separator: " ")
        if let time = item.time {
            var style = Date.FormatStyle(date: .omitted, time: .shortened, locale: locale, calendar: calendar)
            style.timeZone = calendar.timeZone
            text += " " + String(localized: "at \(time.formatted(style))", bundle: .module, locale: locale)
        }
        if item.kind == .release, let platform = item.platform {
            text += " " + String(localized: "on \(platform)", bundle: .module, locale: locale)
        }
        return text
    }
}
