import SwiftUI

extension View {
    /// Keeps the rows of a scrolling list at a readable width on wide screens, such as iPad and Mac.
    /// The scroll view still spans the full width, so scrolling and the background stay edge to edge.
    func readableColumn(maxWidth: CGFloat = 720) -> some View {
        modifier(ReadableColumn(maxWidth: maxWidth))
    }
}

private struct ReadableColumn: ViewModifier {
    /// The margin of an inset grouped list on a regular-width screen.
    /// Below this, the system margin applies, so narrow screens such as iPhone keep their default layout.
    private static let systemMargin: CGFloat = 20

    let maxWidth: CGFloat
    @State private var width: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .contentMargins(.horizontal, margin, for: .scrollContent)
            .onGeometryChange(for: CGFloat.self) {
                $0.size.width
            } action: {
                width = $0
            }
    }

    /// `nil` keeps the system margin. A margin of zero would put the content against the screen edges.
    private var margin: CGFloat? {
        let centered = (width - maxWidth) / 2
        return centered > Self.systemMargin ? centered : nil
    }
}
