import SwiftData
import SwiftUI
import TrackerKit

/// Finds shows in the catalog and adds them to the library.
struct SearchView: View {
    @Environment(ShowSearch.self) private var search
    @Environment(ShowLibrary.self) private var library
    @Environment(EpisodeNotifications.self) private var notifications
    @Query private var trackedShows: [TrackedShow]
    /// A show waiting for the user to say who recommended it before joining the watchlist.
    @State private var pendingRecommendation: ShowDetails?
    @State private var recommender = ""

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
        .alert(
            "Who Recommended It?",
            isPresented: Binding(
                get: { pendingRecommendation != nil },
                set: { if !$0 { pendingRecommendation = nil } }
            ),
            presenting: pendingRecommendation
        ) { details in
            TextField("Friend's name", text: $recommender)
                .textContentType(.name)
                .accessibilityIdentifier("recommenderField")
            Button("Add to Watchlist") { add(details, as: .wantToWatch, recommendedBy: recommender) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("Optional. It's shown on your watchlist so you remember who to thank.")
        }
    }

    private func add(_ details: ShowDetails, as status: WatchStatus, recommendedBy: String? = nil) {
        Task {
            _ = await library.track(details, as: status, recommendedBy: recommendedBy)
            // Ask for alert permission at the moment it's clearly useful.
            await notifications.requestAuthorizationIfNeeded()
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
                        if status == .wantToWatch {
                            recommender = ""
                            pendingRecommendation = details
                        } else {
                            add(details, as: status)
                        }
                    }
                }
            } footer: {
                TVmazeAttribution()
                    .frame(maxWidth: .infinity)
                    .padding(.top, 8)
            }
        }
        .readableColumn()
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
