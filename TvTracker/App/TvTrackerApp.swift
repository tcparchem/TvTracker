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
    }
}
