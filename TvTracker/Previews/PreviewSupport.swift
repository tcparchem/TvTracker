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
#else
    import SwiftUI

    // Previews compile in every configuration but only run in debug builds, where the sample data
    // exists. These do-nothing versions keep release builds compiling.
    struct SampleLibraryPreview: PreviewModifier {
        func body(content: Content, context: Void) -> some View { content }
    }

    extension PreviewTrait where T == Preview.ViewTraits {
        static var sampleLibrary: Self { .modifier(SampleLibraryPreview()) }
        static var emptyLibrary: Self { .modifier(SampleLibraryPreview()) }
    }
#endif
