import SwiftUI
import TrackerKit

/// Touch and hold a show to mark it watched, move it to another list, or remove it.
private struct ShowStatusActions: ViewModifier {
    let show: TrackedShow

    @Environment(ShowLibrary.self) private var library

    func body(content: Content) -> some View {
        content.contextMenu {
            ForEach(WatchStatus.allCases.filter { $0 != show.watchStatus }) { status in
                Button(title(for: status), systemImage: systemImage(for: status)) {
                    library.setStatus(status, for: show)
                }
            }
            Divider()
            Button("Remove", systemImage: "trash", role: .destructive) {
                library.remove(show)
            }
        }
    }

    private func title(for status: WatchStatus) -> LocalizedStringKey {
        switch status {
        case .watched: "Mark as Watched"
        case .watching: show.watchStatus == .wantToWatch ? "Start Watching" : "Move to Watching"
        case .wantToWatch: "Move to Watchlist"
        }
    }

    private func systemImage(for status: WatchStatus) -> String {
        switch status {
        case .watched: "checkmark.circle"
        case .watching: "play.circle"
        case .wantToWatch: "bookmark"
        }
    }
}

extension View {
    /// Adds a long-press menu that changes the show's list.
    func showStatusActions(for show: TrackedShow) -> some View {
        modifier(ShowStatusActions(show: show))
    }
}
