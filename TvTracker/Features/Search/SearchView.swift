import SwiftData
import SwiftUI
import TrackerKit

/// Finds shows in the catalog and adds them to the library.
struct SearchView: View {
    @Environment(ShowSearch.self) private var search
    @Environment(ShowLibrary.self) private var library
    @Environment(EpisodeNotifications.self) private var notifications
    @Query private var trackedShows: [TrackedShow]

    var body: some View {
        @Bindable var search = search
        NavigationStack {
            content
                .navigationTitle("Search")
                .navigationDestination(for: TrackedShow.self) { show in
                    ShowDetailView(show: show)
                }
        }
        .searchable(text: $search.query, prompt: "Shows")
        .task(id: search.query) {
            await search.search()
        }
    }

    @ViewBuilder
    private var content: some View {
        switch search.phase {
        case .idle:
            ContentUnavailableView {
                Label("Find a Show", systemImage: "sparkle.magnifyingglass")
            } description: {
                Text("Search by name to add a show you're watching or have finished.")
            } actions: {
                TVmazeAttribution()
            }
        case .searching:
            ProgressView()
                .controlSize(.large)
        case .results(let results) where results.isEmpty:
            ContentUnavailableView.search(text: search.query)
        case .results(let results):
            resultsList(results)
        case .failed(let error):
            ContentUnavailableView {
                Label("Search Unavailable", systemImage: "wifi.exclamationmark")
            } description: {
                Text(error.localizedDescription)
            } actions: {
                Button("Try Again") {
                    Task { await search.retry() }
                }
                .buttonStyle(.glass)
            }
        }
    }

    private func resultsList(_ results: [ShowDetails]) -> some View {
        let tracked = Dictionary(trackedShows.map { ($0.showID, $0) }, uniquingKeysWith: { first, _ in first })
        return List {
            Section {
                ForEach(results) { details in
                    SearchResultRow(details: details, trackedShow: tracked[details.id]) { status in
                        Task {
                            _ = await library.track(details, as: status)
                            // Ask for alert permission at the moment it's clearly useful.
                            await notifications.requestAuthorizationIfNeeded()
                        }
                    }
                }
            } footer: {
                TVmazeAttribution()
                    .frame(maxWidth: .infinity)
                    .padding(.top, 8)
            }
        }
        .scrollDismissesKeyboard(.immediately)
        .sensoryFeedback(.success, trigger: trackedShows.count) { old, new in new > old }
    }
}

/// Credits TVmaze, whose data is licensed CC BY-SA and requires attribution.
struct TVmazeAttribution: View {
    var body: some View {
        Link(destination: URL(string: "https://www.tvmaze.com")!) {
            Text("Show data from **TVmaze**")
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
    }
}

#Preview(traits: .sampleLibrary) {
    SearchView()
}
