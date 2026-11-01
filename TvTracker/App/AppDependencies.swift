import Foundation
import SwiftData
import SwiftUI
import TrackerKit

/// The app's object graph. Everything lives on this device; the only network traffic is reading
/// public show data from TVmaze.
final class AppDependencies {
    let modelContainer: ModelContainer
    let library: ShowLibrary
    let search: ShowSearch

    init(modelContainer: ModelContainer, catalog: any ShowCatalog) {
        self.modelContainer = modelContainer
        library = ShowLibrary(modelContext: modelContainer.mainContext, catalog: catalog)
        search = ShowSearch(catalog: catalog)
    }

    static func makeForLaunch(arguments: [String] = ProcessInfo.processInfo.arguments) throws -> AppDependencies {
        #if DEBUG
            if arguments.contains(LaunchArgument.uiTesting) {
                return try makeSample(seeded: arguments.contains(LaunchArgument.seedLibrary))
            }
        #endif
        configureImageCache()
        return AppDependencies(modelContainer: try TrackerStore.makeContainer(), catalog: TVMazeClient())
    }

    /// Posters are loaded through `URLSession.shared`, so a roomy shared cache keeps them on disk
    /// between launches instead of downloading them again.
    private static func configureImageCache() {
        URLCache.shared = URLCache(memoryCapacity: 32 * 1024 * 1024, diskCapacity: 256 * 1024 * 1024)
    }
}

#if DEBUG
    /// Launch arguments understood by debug builds, used by the UI tests.
    enum LaunchArgument {
        /// Use an in-memory store and the offline sample catalog.
        static let uiTesting = "-ui-testing"
        /// Start with the sample shows already tracked.
        static let seedLibrary = "-seed-library"
    }

    extension AppDependencies {
        /// Dependencies backed by an in-memory store and made-up shows, for previews and UI tests.
        static func makeSample(seeded: Bool) throws -> AppDependencies {
            let catalog = SampleCatalog()
            let dependencies = AppDependencies(
                modelContainer: try TrackerStore.makeContainer(inMemory: true),
                catalog: catalog
            )
            if seeded {
                let context = dependencies.modelContainer.mainContext
                for (index, details) in catalog.allShows.enumerated() {
                    // The last sample show starts out finished so both lists have content.
                    let status: WatchStatus = index == catalog.allShows.count - 1 ? .watched : .watching
                    let show = TrackedShow(details: details, status: status, addedAt: .now)
                    show.lastRefreshedAt = .now
                    context.insert(show)
                }
                try context.save()
            }
            return dependencies
        }
    }
#endif

extension View {
    func appDependencies(_ dependencies: AppDependencies) -> some View {
        environment(dependencies.library)
            .environment(dependencies.search)
            .modelContainer(dependencies.modelContainer)
    }
}
