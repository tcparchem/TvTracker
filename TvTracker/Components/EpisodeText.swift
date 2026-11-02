import SwiftUI
import TrackerKit

enum EpisodeText {
    /// "S2 E4 · Title", or "S2 E4" when the title would be a spoiler.
    static func title(code: String?, name: String, hidesName: Bool = false) -> String {
        let parts = [code, name.isEmpty || hidesName ? nil : name].compactMap(\.self)
        return parts.isEmpty ? String(localized: "Episode") : parts.joined(separator: " · ")
    }
}

extension ShowLibrary {
    /// Whether an episode's title and summary should be hidden for this show right now.
    func hidesSpoilers(of episodeID: Int, in show: TrackedShow, preferences: PreferencesStore) -> Bool {
        SpoilerPolicy.hidesDetails(
            of: episodeID,
            in: progress(for: show),
            isEnabled: preferences.display.hidesSpoilers
        )
    }
}
