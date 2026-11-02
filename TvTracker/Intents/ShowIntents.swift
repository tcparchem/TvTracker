import AppIntents
import TrackerKit

/// "What's on tonight?": today's new episodes and plans.
struct WhatsOnTonightIntent: AppIntent {
    static var title: LocalizedStringResource { "What's On Tonight" }
    static var description: IntentDescription {
        IntentDescription("Tells you which new episodes come out today and what you planned to watch.")
    }

    @Dependency private var library: ShowLibrary

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let answers = IntentAnswers()
        let items = answers.tonightItems(
            for: library.allShows(),
            releases: { $0.watchStatus == .watching ? $0.knownEpisodes : [] },
            plans: \.watchPlans,
            watchedIDs: { Set($0.watchedEpisodeIDs) },
            name: \.name,
            platform: \.displayPlatformName
        )
        return .result(dialog: "\(answers.tonight(items))")
    }
}

/// "What's next in Severance?": the next episode to watch.
struct NextEpisodeIntent: AppIntent {
    static var title: LocalizedStringResource { "Next Episode" }
    static var description: IntentDescription {
        IntentDescription("Tells you the next episode of a show to watch, or when it comes out.")
    }

    @Parameter(title: "Show") var show: ShowEntity

    @Dependency private var library: ShowLibrary
    @Dependency private var preferences: PreferencesStore

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let tracked = library.trackedShow(id: show.id) else {
            return .result(dialog: "\(show.name) isn't in your shows.")
        }
        let progress = library.progress(for: tracked)
        let answer = IntentAnswers().nextEpisode(of: tracked.name, progress: progress) { episode in
            // The next episode's title is allowed; later ones could be spoilers.
            let hidden = SpoilerPolicy.hidesDetails(
                of: episode.id,
                in: progress,
                isEnabled: preferences.display.hidesSpoilers
            )
            return hidden || episode.name.isEmpty ? nil : episode.name
        }
        return .result(dialog: "\(answer)")
    }
}

/// "Mark Severance watched": checks off the next episode.
struct MarkNextEpisodeWatchedIntent: AppIntent {
    static var title: LocalizedStringResource { "Mark Next Episode Watched" }
    static var description: IntentDescription {
        IntentDescription("Marks the next episode of a show as watched.")
    }

    @Parameter(title: "Show") var show: ShowEntity

    @Dependency private var library: ShowLibrary

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let tracked = library.trackedShow(id: show.id) else {
            return .result(dialog: "\(show.name) isn't in your shows.")
        }
        let episode = library.progress(for: tracked).nextAiredUp
        library.markNextEpisodeWatched(for: tracked)
        let answer = IntentAnswers().markedWatched(
            episode,
            of: tracked.name,
            nowNext: library.progress(for: tracked).nextUp
        )
        return .result(dialog: "\(answer)")
    }
}

/// Opens a show in the app, such as from a Spotlight result.
struct OpenShowIntent: OpenIntent {
    static var title: LocalizedStringResource { "Open Show" }

    @Parameter(title: "Show") var target: ShowEntity

    @Dependency private var library: ShowLibrary
    @Dependency private var router: AppRouter

    @MainActor
    func perform() async throws -> some IntentResult {
        if let show = library.trackedShow(id: target.id) { router.open(show) }
        return .result()
    }
}

/// Phrases Siri understands without any setup.
struct TvTrackerShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: WhatsOnTonightIntent(),
            phrases: [
                "What's on tonight in \(.applicationName)",
                "What's on \(.applicationName) tonight",
            ],
            shortTitle: "What's On Tonight",
            systemImageName: "tv"
        )
        AppShortcut(
            intent: NextEpisodeIntent(),
            phrases: [
                "What's next in \(\.$show) on \(.applicationName)",
                "Next episode of \(\.$show) in \(.applicationName)",
            ],
            shortTitle: "Next Episode",
            systemImageName: "play.circle"
        )
        AppShortcut(
            intent: MarkNextEpisodeWatchedIntent(),
            phrases: [
                "Mark \(\.$show) watched in \(.applicationName)",
                "I watched \(\.$show) in \(.applicationName)",
            ],
            shortTitle: "Mark Watched",
            systemImageName: "checkmark.circle"
        )
    }
}
