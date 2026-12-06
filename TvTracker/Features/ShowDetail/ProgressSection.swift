import SwiftUI
import TrackerKit

/// The episode to watch next, with one tap to mark it watched, and overall progress.
struct ProgressSection: View {
    let show: TrackedShow

    @Environment(ShowLibrary.self) private var library
    @Environment(\.planEpisode) private var planEpisode
    @State private var isConfirmingClear = false

    var body: some View {
        let progress = library.progress(for: show)
        if !progress.episodes.isEmpty {
            Section("Progress") {
                if let episode = progress.nextAiredUp {
                    upNext(episode, hasStarted: progress.hasStarted)
                } else if progress.isCaughtUp {
                    Label("You're all caught up", systemImage: "checkmark.seal.fill")
                        .foregroundStyle(.tint)
                        .accessibilityIdentifier("caughtUpLabel")
                    // The next episode isn't out yet, but it can be planned.
                    if let upcoming = progress.nextUp {
                        planButton(for: upcoming)
                    }
                }
                summary(progress)
                if progress.watchedCount < progress.airedEpisodes.count {
                    Button("Mark All Watched", systemImage: "checkmark.circle") {
                        library.markAllAiredEpisodesWatched(for: show)
                    }
                    .accessibilityIdentifier("markAllWatchedButton")
                }
                if progress.hasStarted {
                    Button("Clear Progress", systemImage: "arrow.counterclockwise", role: .destructive) {
                        isConfirmingClear = true
                    }
                    .accessibilityIdentifier("clearProgressButton")
                }
            }
            .confirmationDialog("Clear your progress?", isPresented: $isConfirmingClear, titleVisibility: .visible) {
                Button("Clear Progress", role: .destructive) { library.clearProgress(for: show) }
            } message: {
                Text("Every episode of \(show.name) will be marked unwatched.")
            }
        }
    }

    private func upNext(_ episode: Episode, hasStarted: Bool) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(hasStarted ? "Up Next" : "Start With")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)
                Text(
                    [episode.code, episode.name.isEmpty ? nil : episode.name].compactMap(\.self).joined(
                        separator: " · ")
                )
                .font(.headline)
                Text(ReleaseFormatter().compactRelease(for: episode))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("upNextEpisode")

            Button {
                withAnimation { library.markNextEpisodeWatched(for: show) }
            } label: {
                Label("Mark \(episode.code ?? String(localized: "Episode")) Watched", systemImage: "checkmark")
                    .labelStyle(.prominent)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            .controlSize(.large)
            .accessibilityIdentifier("markNextWatchedButton")

            planButton(for: episode)
        }
        .padding(.vertical, 4)
        // The progress bar below belongs with this card, so no line between them.
        .listRowSeparator(.hidden, edges: .bottom)
    }

    /// Plans when to watch `episode`, or shows the plan with a button to change it.
    @ViewBuilder
    private func planButton(for episode: Episode) -> some View {
        let plan = show.watchPlan(forEpisode: episode.id)
        Button {
            planEpisode?(show: show, episode: episode, plan: plan)
        } label: {
            if let plan {
                Label(
                    "Planned \(plan.date.formatted(.dateTime.weekday().month().day().hour().minute()))",
                    systemImage: "calendar.badge.clock"
                )
                .frame(maxWidth: .infinity)
            } else {
                Label(
                    "Plan to Watch \(episode.code ?? String(localized: "Episode"))…", systemImage: "calendar.badge.plus"
                )
                .frame(maxWidth: .infinity)
            }
        }
        .buttonStyle(.glass)
        .controlSize(.large)
        .accessibilityIdentifier("planNextButton")
    }

    private func summary(_ progress: WatchProgress) -> some View {
        let aired = progress.airedEpisodes.count
        return VStack(alignment: .leading, spacing: 6) {
            ProgressView(value: Double(progress.watchedCount), total: Double(max(aired, 1)))
            Text("\(progress.watchedCount) of \(aired) episodes watched")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("progressSummary")
    }
}
