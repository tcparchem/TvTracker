import SwiftUI

extension View {
    /// Keeps the rows of a scrolling list at a readable width on wide screens, such as iPad and Mac.
    /// The scroll view still spans the full width, so scrolling and the background stay edge to edge.
    func readableColumn(maxWidth: CGFloat = 720) -> some View {
        modifier(ReadableColumn(maxWidth: maxWidth))
    }
}

private struct ReadableColumn: ViewModifier {
    let maxWidth: CGFloat
    @State private var width: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .contentMargins(.horizontal, max(0, (width - maxWidth) / 2), for: .scrollContent)
            .onGeometryChange(for: CGFloat.self) {
                $0.size.width
            } action: {
                width = $0
            }
    }
}
