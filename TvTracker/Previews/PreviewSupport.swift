#if DEBUG
    import SwiftUI

    /// Gives previews a library populated with the offline sample shows.
    struct SampleLibraryPreview: PreviewModifier {
        var seeded: Bool

        static func makeSharedContext() async throws -> [Bool: AppDependencies] {
            [true: try AppDependencies.makeSample(seeded: true), false: try AppDependencies.makeSample(seeded: false)]
        }

        func body(content: Content, context: [Bool: AppDependencies]) -> some View {
            if let dependencies = context[seeded] {
                content.appDependencies(dependencies)
            }
        }
    }

    extension PreviewTrait where T == Preview.ViewTraits {
        static var sampleLibrary: Self { .modifier(SampleLibraryPreview(seeded: true)) }
        static var emptyLibrary: Self { .modifier(SampleLibraryPreview(seeded: false)) }
    }
#endif
