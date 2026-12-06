import SwiftUI
import TrackerKit

/// The standard list row for a show: poster, name, platform and a short status line.
struct ShowRow: View {
    let name: String
    let thumbnailURL: URL?
    let platformName: String?
    let detail: String?
    var trailing: String? = nil
    var emphasizesDetail = false
    /// A quieter line under the status, such as when the show was finished.
    var footnote: String? = nil

    @ScaledMetric(relativeTo: .headline) private var posterWidth: CGFloat = 44

    var body: some View {
        HStack(spacing: 12) {
            PosterView(url: thumbnailURL, width: posterWidth)
            VStack(alignment: .leading, spacing: 4) {
                Text(name)
                    .font(.headline)
                    .lineLimit(2)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 6) { metadata }
                    VStack(alignment: .leading, spacing: 4) { metadata }
                }
                .font(.subheadline)
                if let footnote {
                    Text(footnote)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 8)
            if let trailing {
                Text(trailing)
                    .font(.subheadline.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.trailing)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var metadata: some View {
        if let platformName {
            PlatformBadge(name: platformName)
        }
        if let detail {
            Text(detail)
                .foregroundStyle(emphasizesDetail ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                .lineLimit(1)
        }
    }
}

extension ShowRow {
    init(
        show: TrackedShow,
        detail: String?,
        trailing: String? = nil,
        emphasizesDetail: Bool = false,
        footnote: String? = nil
    ) {
        self.init(
            name: show.name,
            thumbnailURL: show.thumbnailURL,
            platformName: show.displayPlatformName,
            detail: detail,
            trailing: trailing,
            emphasizesDetail: emphasizesDetail,
            footnote: footnote
        )
    }
}

#Preview {
    List {
        ShowRow(name: "Northern Lights", thumbnailURL: nil, platformName: "Apple TV", detail: "S2 E4", trailing: "9 PM")
        ShowRow(name: "Paper Moons", thumbnailURL: nil, platformName: "Prime", detail: "S4 E1", trailing: "Nov 19")
        ShowRow(name: "Glass Orchard", thumbnailURL: nil, platformName: "BBC One", detail: "Awaiting Renewal")
    }
}
