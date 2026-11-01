import SwiftUI

@main
struct TvTrackerApp: App {
    private static let dependencies = Result { try AppDependencies.makeForLaunch() }

    var body: some Scene {
        WindowGroup {
            switch Self.dependencies {
            case .success(let dependencies):
                RootView()
                    .appDependencies(dependencies)
            case .failure(let error):
                StoreUnavailableView(error: error)
            }
        }
        .backgroundTask(.appRefresh(BackgroundRefresh.taskIdentifier)) {
            await Self.refreshInBackground()
        }
    }

    private static func refreshInBackground() async {
        await BackgroundRefresh.schedule()
        guard case .success(let dependencies) = dependencies else { return }
        await dependencies.refreshInBackground()
    }
}
