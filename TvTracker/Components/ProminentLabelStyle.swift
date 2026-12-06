import SwiftUI

/// The icon and title of a prominent button in a list. A list tints label icons with the accent
/// color, which hides them on the button's accent background.
struct ProminentLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 8) {
            configuration.icon
                .accessibilityHidden(true)
            configuration.title
        }
    }
}

extension LabelStyle where Self == ProminentLabelStyle {
    static var prominent: ProminentLabelStyle { ProminentLabelStyle() }
}
