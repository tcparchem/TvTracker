import SwiftUI
import TrackerKit

/// The sizes the Up Next widget comes in.
public enum UpNextLayout: Sendable {
    case small
    case medium
    /// Lock Screen, rectangular.
    case rectangular
    /// Lock Screen, one line above the clock.
    case inline
}

/// The Up Next widget's content: today's and this week's new episodes and plans.
///
/// `check` makes the button that marks an item's episode watched. The widget passes an App Intent
/// button; previews pass a plain image.
public struct UpNextView<Check: View>: View {
    let items: [WidgetSnapshot.Item]
    let now: Date
    let layout: UpNextLayout
    let check: (WidgetSnapshot.Item) -> Check

    public init(
        items: [WidgetSnapshot.Item],
        now: Date,
        layout: UpNextLayout,
        @ViewBuilder check: @escaping (WidgetSnapshot.Item) -> Check
    ) {
        self.items = items
        self.now = now
        self.layout = layout
        self.check = check
    }

    public var body: some View {
        switch layout {
        case .small: small
        case .medium: medium
        case .rectangular: rectangular
        case .inline: inline
        }
    }

    // MARK: - Home Screen

    @ViewBuilder
    private var small: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .top) {
                header
                Spacer(minLength: 0)
                if let item = items.first, item.isReleased { check(item) }
            }
            Spacer(minLength: 0)
            if let item = items.first {
                Text(item.showName)
                    .font(.headline)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
                details(for: item)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                timeLabel(for: item)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.tint)
                    .lineLimit(1)
            } else {
                emptyMessage
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    @ViewBuilder
    private var medium: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            if items.isEmpty {
                Spacer(minLength: 0)
                emptyMessage
                Spacer(minLength: 0)
            } else {
                ForEach(items.prefix(3)) { item in
                    HStack(spacing: 10) {
                        if item.isReleased {
                            check(item)
                        } else {
                            Image(systemName: "circle.dotted").foregroundStyle(.tertiary).font(.title3)
                        }
                        VStack(alignment: .leading, spacing: 1) {
                            Text(item.showName)
                                .font(.subheadline.weight(.semibold))
                                .lineLimit(1)
                            details(for: item)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 4)
                        timeLabel(for: item)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tint)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    // MARK: - Lock Screen

    @ViewBuilder
    private var rectangular: some View {
        if let item = items.first {
            VStack(alignment: .leading, spacing: 0) {
                Label(
                    item.kind == .plan ? "Planned" : "Up Next",
                    systemImage: item.kind == .plan ? "calendar.badge.clock" : "play.tv"
                )
                .font(.caption2.weight(.semibold))
                Text(item.showName)
                    .font(.headline)
                    .lineLimit(1)
                Text([item.code, label(for: item)].compactMap(\.self).joined(separator: " · "))
                    .font(.caption)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            Text("Nothing coming up")
                .font(.caption)
        }
    }

    @ViewBuilder
    private var inline: some View {
        if let item = items.first {
            Text([item.showName, item.code, label(for: item)].compactMap(\.self).joined(separator: " · "))
        } else {
            Text("Nothing coming up")
        }
    }

    // MARK: - Parts

    private var header: some View {
        Label("Up Next", systemImage: "play.tv.fill")
            .font(.caption.weight(.bold))
            .foregroundStyle(.tint)
    }

    private var emptyMessage: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Nothing coming up")
                .font(.subheadline.weight(.semibold))
            Text("Your week is clear.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    /// "S2 E4 · Apple TV", with a clock for plans.
    private func details(for item: WidgetSnapshot.Item) -> some View {
        HStack(spacing: 3) {
            if item.kind == .plan {
                Image(systemName: "calendar.badge.clock")
            }
            Text([item.code, item.platform].compactMap(\.self).joined(separator: " · "))
        }
    }

    private func timeLabel(for item: WidgetSnapshot.Item) -> Text {
        Text(label(for: item))
    }

    private func label(for item: WidgetSnapshot.Item) -> String {
        item.timeLabel(now: now, calendar: .autoupdatingCurrent)
    }
}
