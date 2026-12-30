import SwiftData
import SwiftUI
import TrackerKit

/// What the planner sheet opens with. Every field is optional, so each screen fills in what it knows.
struct PlanRequest: Identifiable {
    let id = UUID()
    var show: TrackedShow?
    var episode: Episode?
    /// An existing plan to edit.
    var plan: WatchPlan?
    /// A suggested date, such as the day selected in the calendar.
    var date: Date?
}

/// Opens the planner sheet. Read it from the environment; `nil` where no planner is installed.
struct PlanEpisodeAction {
    fileprivate let open: (PlanRequest) -> Void

    func callAsFunction(
        show: TrackedShow? = nil,
        episode: Episode? = nil,
        plan: WatchPlan? = nil,
        date: Date? = nil
    ) {
        open(PlanRequest(show: show, episode: episode, plan: plan, date: date))
    }
}

extension EnvironmentValues {
    @Entry var planEpisode: PlanEpisodeAction? = nil
}

private struct WatchPlanner: ViewModifier {
    @State private var request: PlanRequest?

    func body(content: Content) -> some View {
        content
            .environment(\.planEpisode, PlanEpisodeAction { request = $0 })
            .sheet(item: $request) { request in
                PlanEpisodeSheet(request: request)
            }
    }
}

extension View {
    /// Lets every view inside plan when to watch an episode, through `\.planEpisode`.
    func watchPlanner() -> some View {
        modifier(WatchPlanner())
    }
}

/// Chooses a show, an episode and a time to watch it.
struct PlanEpisodeSheet: View {
    let request: PlanRequest

    @Environment(ShowLibrary.self) private var library
    @Environment(PreferencesStore.self) private var preferences
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \TrackedShow.name) private var shows: [TrackedShow]
    @State private var showID: Int?
    @State private var episodeID: Int?
    /// The time the user chose, or `nil` to follow the suggestion for the selected episode.
    @State private var chosenDate: Date?

    init(request: PlanRequest) {
        self.request = request
        _showID = State(initialValue: request.show?.showID)
        _episodeID = State(initialValue: request.plan?.episodeID ?? request.episode?.id)
        _chosenDate = State(initialValue: request.plan?.date)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Show", selection: $showID) {
                        Text("Choose a Show").tag(Int?.none)
                        ForEach(shows) { show in
                            Text(show.name).tag(Int?.some(show.showID))
                        }
                    }
                    .pickerStyle(.navigationLink)
                    .disabled(request.plan != nil)
                    .accessibilityIdentifier("planShowPicker")

                    if let show = selectedShow {
                        episodePicker(for: show)
                    }
                } footer: {
                    if let show = selectedShow, show.knownEpisodes.isEmpty {
                        Text("Episodes load the next time the show refreshes.")
                    }
                }

                Section {
                    DatePicker("Watch On", selection: Binding(get: { date }, set: { chosenDate = $0 }))
                        .accessibilityIdentifier("planDatePicker")
                } footer: {
                    if let plan = existingPlanForSelection, plan.id != request.plan?.id {
                        Text(
                            "This moves the plan for \(plan.code ?? "this episode") from \(plan.date.formatted(.dateTime.weekday().month().day().hour().minute()))."
                        )
                    }
                }

                if let plan = request.plan, let show = request.show {
                    Section {
                        Button("Remove Plan", systemImage: "trash", role: .destructive) {
                            library.removePlan(plan.id, for: show)
                            dismiss()
                        }
                        .accessibilityIdentifier("removePlanButton")
                    }
                }
            }
            .navigationTitle(request.plan == nil ? "Plan to Watch" : "Edit Plan")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .confirm, action: save)
                        .disabled(selectedEpisode == nil)
                        .accessibilityIdentifier("savePlanButton")
                }
            }
            .onChange(of: showID) { _, _ in
                episodeID = selectedShow.flatMap(defaultEpisode(for:))?.id
            }
            .onAppear {
                if episodeID == nil { episodeID = selectedShow.flatMap(defaultEpisode(for:))?.id }
            }
        }
    }

    private func episodePicker(for show: TrackedShow) -> some View {
        let watched = Set(show.watchedEpisodeIDs)
        let hidden = SpoilerPolicy.hiddenEpisodeIDs(
            in: library.progress(for: show),
            isEnabled: preferences.display.hidesSpoilers
        )
        let bySeason = Dictionary(grouping: show.knownEpisodes) { $0.season ?? 0 }
        return Picker("Episode", selection: $episodeID) {
            ForEach(bySeason.keys.sorted(), id: \.self) { season in
                Section(season == 0 ? String(localized: "Specials") : String(localized: "Season \(season)")) {
                    ForEach(bySeason[season] ?? []) { episode in
                        Label(
                            EpisodeText.title(
                                code: episode.code,
                                name: episode.name,
                                hidesName: hidden.contains(episode.id)
                            ),
                            systemImage: watched.contains(episode.id) ? "checkmark.circle.fill" : "circle"
                        )
                        .tag(Int?.some(episode.id))
                    }
                }
            }
        }
        .pickerStyle(.navigationLink)
        .accessibilityIdentifier("planEpisodePicker")
    }

    private var selectedShow: TrackedShow? {
        guard let showID else { return nil }
        if let show = request.show, show.showID == showID { return show }
        return shows.first { $0.showID == showID }
    }

    private var selectedEpisode: Episode? {
        guard let show = selectedShow, let episodeID else { return nil }
        if let episode = show.knownEpisodes.first(where: { $0.id == episodeID }) { return episode }
        // The episode list may not include an episode chosen elsewhere, such as in the guide.
        return request.episode?.id == episodeID ? request.episode : nil
    }

    private var date: Date {
        chosenDate
            ?? WatchPlan.suggestedDate(for: selectedEpisode, on: request.date ?? .now, calendar: .autoupdatingCurrent)
    }

    /// The plan the selected episode already has, which saving replaces.
    private var existingPlanForSelection: WatchPlan? {
        guard let episodeID else { return nil }
        return selectedShow?.watchPlan(forEpisode: episodeID)
    }

    /// The next episode to watch, or the first one.
    private func defaultEpisode(for show: TrackedShow) -> Episode? {
        let progress = library.progress(for: show)
        return progress.nextUp ?? progress.episodes.first
    }

    private func save() {
        guard let show = selectedShow, let episode = selectedEpisode else { return }
        if let plan = request.plan, plan.episodeID != episode.id {
            library.removePlan(plan.id, for: show)
        }
        library.planToWatch(episode, at: date, for: show)
        dismiss()
    }
}
