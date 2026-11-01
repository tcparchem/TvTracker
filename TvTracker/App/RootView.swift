import SwiftUI
import TrackerKit

struct RootView: View {
    enum AppTab: Hashable {
        case watching
        case watched
        case search
    }

    @Environment(ShowLibrary.self) private var library
    @Environment(\.scenePhase) private var scenePhase
    @State private var selection = AppTab.watching

    var body: some View {
        TabView(selection: $selection) {
            Tab("Watching", systemImage: "play.tv", value: .watching) {
                WatchingView(findShows: { selection = .search })
            }
            Tab("Watched", systemImage: "checkmark.circle", value: .watched) {
                WatchedView(findShows: { selection = .search })
            }
            Tab(value: .search, role: .search) {
                SearchView()
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .task(id: scenePhase) {
            // Catch up on new episodes whenever the app comes to the foreground.
            guard scenePhase == .active else { return }
            await library.refreshShows()
        }
    }
}

#Preview(traits: .sampleLibrary) {
    RootView()
}
