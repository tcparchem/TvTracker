import SwiftUI
import TrackerKit

/// A button in a list row that moves the show to another list with one tap.
struct MoveShowButton: View {
    let show: TrackedShow
    let status: WatchStatus

    @Environment(ShowLibrary.self) private var library

    var body: some View {
        Button {
            withAnimation { library.setStatus(status, for: show) }
        } label: {
            Label(title, systemImage: status == .watched ? "checkmark.circle" : "play.circle")
                .labelStyle(.iconOnly)
                .font(.title2)
                .frame(minWidth: 44, minHeight: 44)
        }
        // Keeps the tap on the button instead of the whole row.
        .buttonStyle(.borderless)
        .accessibilityIdentifier("move-\(show.showID)")
    }

    private var title: LocalizedStringKey {
        status == .watched ? "Move to Watched" : "Move to Watching"
    }
}
