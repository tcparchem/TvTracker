import SwiftUI
import TrackerKit

/// A search result with a button to add it, or its status when it's already tracked.
struct SearchResultRow: View {
    let details: ShowDetails
    let trackedShow: TrackedShow?
    let add: (WatchStatus) -> Void

    var body: some View {
        if let trackedShow {
            NavigationLink(value: trackedShow) {
                HStack {
                    row
                    Label(
                        trackedShow.watchStatus.localizedName,
                        systemImage: trackedShow.watchStatus == .wantToWatch ? "bookmark.fill" : "checkmark"
                    )
                    .labelStyle(.iconOnly)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.tint)
                    .accessibilityLabel(Text("Added as \(trackedShow.watchStatus.localizedName)"))
                }
            }
        } else {
            HStack(spacing: 8) {
                row
                alreadyWatchedButton
                addButton
            }
            .contextMenu {
                addActions
            }
        }
    }

    private var row: some View {
        ShowRow(
            name: details.name,
            thumbnailURL: details.thumbnailURL,
            platformName: details.platform?.name,
            detail: details.premieredYear.map { String($0) }
        )
    }

    /// Adds a show the user already finished, with every aired episode marked watched.
    private var alreadyWatchedButton: some View {
        Button {
            add(.watched)
        } label: {
            Image(systemName: "checkmark")
                .font(.body.weight(.semibold))
                .frame(width: 22, height: 22)
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .accessibilityLabel(Text("Already watched \(details.name)"))
        .accessibilityHint(Text("Adds the show to Watched with every episode marked watched."))
        .accessibilityIdentifier("alreadyWatched-\(details.id)")
    }

    private var addButton: some View {
        Menu {
            addActions
        } label: {
            Image(systemName: "plus")
                .font(.body.weight(.semibold))
                .frame(width: 22, height: 22)
        } primaryAction: {
            add(.watching)
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .accessibilityLabel(Text("Add \(details.name)"))
        .accessibilityHint(Text("Adds the show to Watching. Touch and hold for more options."))
        .accessibilityIdentifier("add-\(details.id)")
    }

    @ViewBuilder
    private var addActions: some View {
        Button("Add to Watching", systemImage: "play.tv") { add(.watching) }
        Button("Add to Watchlist…", systemImage: "bookmark") { add(.wantToWatch) }
        Button("Already Watched It", systemImage: "checkmark.circle") { add(.watched) }
    }
}
