import SwiftUI

/// A small colored tag naming where a show streams or airs, so platforms are easy to tell apart
/// at a glance.
struct PlatformBadge: View {
    let name: String

    var body: some View {
        let color = PlatformPalette.color(for: name)
        Text(name)
            .font(.caption.weight(.semibold))
            .lineLimit(1)
            .foregroundStyle(color)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(color.opacity(0.14), in: .capsule)
            .accessibilityLabel(Text("Platform: \(name)"))
    }
}

enum PlatformPalette {
    /// A consistent color per platform: well-known services get a familiar hue, everything else a
    /// stable color derived from its name.
    static func color(for name: String) -> Color {
        let key = name.lowercased()
        for (fragment, color) in known where key.contains(fragment) {
            return color
        }
        let hash = key.unicodeScalars.reduce(UInt32(5381)) { ($0 &* 33) &+ $1.value }
        return fallback[Int(hash % UInt32(fallback.count))]
    }

    private static let known: [(String, Color)] = [
        ("netflix", .red),
        ("hulu", .green),
        ("disney", .blue),
        ("apple", .primary),
        ("hbo", .purple),
        ("max", .purple),
        ("prime", .cyan),
        ("amazon", .cyan),
        ("peacock", .orange),
        ("paramount", .indigo),
        ("crunchyroll", .orange),
        ("youtube", .red),
        ("bbc", .pink),
    ]

    private static let fallback: [Color] = [.teal, .mint, .indigo, .brown, .pink, .orange, .cyan, .purple]
}

#Preview {
    VStack(alignment: .leading) {
        ForEach(
            ["Netflix", "Apple TV", "HBO", "Hulu", "Prime Video", "Disney+", "BBC One", "Some Local Network"],
            id: \.self
        ) {
            PlatformBadge(name: $0)
        }
    }
}
