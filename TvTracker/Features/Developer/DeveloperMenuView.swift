#if DEBUG
    import SwiftUI
    import TrackerKit
    import UIKit

    /// Tools for developers. Only in debug builds: shake the device, or open it from Settings.
    struct DeveloperMenuView: View {
        @Environment(\.dismiss) private var dismiss

        var body: some View {
            NavigationStack {
                DeveloperMenuList()
                    .navigationTitle("Developer")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button(role: .close) { dismiss() }
                                .accessibilityIdentifier("closeDeveloperMenuButton")
                        }
                    }
            }
        }
    }

    /// The menu's content, also shown inside Settings.
    struct DeveloperMenuList: View {
        @Environment(NetworkLog.self) private var networkLog

        var body: some View {
            List {
                Section {
                    NavigationLink {
                        NetworkTrafficView()
                    } label: {
                        LabeledContent {
                            Text(summary)
                        } label: {
                            Label("Network Traffic", systemImage: "network")
                        }
                    }
                    .accessibilityIdentifier("networkTrafficLink")
                    NavigationLink {
                        WidgetPreviewView()
                    } label: {
                        Label("Widget Preview", systemImage: "rectangle.3.group")
                    }
                    .accessibilityIdentifier("widgetPreviewLink")
                } footer: {
                    Text("Requests to TVmaze and TMDB since the app started. Images aren't included.")
                }

                Section {
                    LabeledContent("Build", value: "Debug")
                } footer: {
                    Text("Shake the device to open this menu. It isn't part of release builds.")
                }
            }
        }

        private var summary: String {
            let failures = networkLog.entries.filter(\.isFailure).count
            let total = networkLog.entries.count
            return failures == 0 ? "\(total)" : String(localized: "\(total), \(failures) failed")
        }
    }

    /// Every recorded request, newest first.
    struct NetworkTrafficView: View {
        @Environment(NetworkLog.self) private var networkLog
        @State private var filter = ""

        var body: some View {
            Group {
                if networkLog.entries.isEmpty {
                    ContentUnavailableView {
                        Label("No Requests Yet", systemImage: "network")
                    } description: {
                        Text("Search for a show or pull to refresh a list to load show data.")
                    }
                } else {
                    List(filteredEntries) { entry in
                        NavigationLink {
                            NetworkRequestDetailView(entryID: entry.id)
                        } label: {
                            NetworkRequestRow(entry: entry)
                        }
                    }
                    .overlay {
                        if filteredEntries.isEmpty { ContentUnavailableView.search(text: filter) }
                    }
                }
            }
            .navigationTitle("Network Traffic")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $filter, prompt: "Filter by URL")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Clear", systemImage: "trash") { networkLog.clear() }
                        .disabled(networkLog.entries.isEmpty)
                        .accessibilityIdentifier("clearNetworkLogButton")
                }
            }
        }

        private var filteredEntries: [NetworkLogEntry] {
            let filter = filter.trimmingCharacters(in: .whitespaces)
            guard !filter.isEmpty else { return networkLog.entries }
            return networkLog.entries.filter { $0.url.absoluteString.localizedStandardContains(filter) }
        }
    }

    private struct NetworkRequestRow: View {
        let entry: NetworkLogEntry

        var body: some View {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    StatusBadge(entry: entry)
                    Text(entry.method)
                        .font(.caption.weight(.semibold).monospaced())
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(entry.startedAt, format: .dateTime.hour().minute().second())
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Text(entry.url.path() + (entry.url.query().map { "?" + ($0.removingPercentEncoding ?? $0) } ?? ""))
                    .font(.callout.monospaced())
                    .lineLimit(2)
                Text(NetworkMetrics.summary(for: entry))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 2)
        }
    }

    private struct StatusBadge: View {
        let entry: NetworkLogEntry

        var body: some View {
            Group {
                switch entry.outcome {
                case .pending:
                    ProgressView().controlSize(.mini)
                case .failure:
                    Text("ERROR")
                case .response(let statusCode, _, _, _):
                    Text(String(statusCode))
                }
            }
            .font(.caption.weight(.bold).monospacedDigit())
            .foregroundStyle(.white)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(color, in: .capsule)
        }

        private var color: Color {
            switch entry.outcome {
            case .pending: .gray
            case .failure: .red
            case .response(let statusCode, _, _, _):
                switch statusCode {
                case 200..<300: .green
                case 300..<400: .blue
                case 429: .orange
                default: .red
                }
            }
        }
    }

    /// One request in full: timing, headers and the response body.
    private struct NetworkRequestDetailView: View {
        let entryID: UUID

        @Environment(NetworkLog.self) private var networkLog
        @State private var didCopy = false

        var body: some View {
            if let entry = networkLog.entries.first(where: { $0.id == entryID }) {
                content(for: entry)
            } else {
                ContentUnavailableView("Request Cleared", systemImage: "network.slash")
            }
        }

        private func content(for entry: NetworkLogEntry) -> some View {
            List {
                Section("Request") {
                    Text(entry.url.absoluteString)
                        .font(.callout.monospaced())
                        .textSelection(.enabled)
                    LabeledContent("Method", value: entry.method)
                    LabeledContent("Started", value: entry.startedAt.formatted(date: .omitted, time: .standard))
                    LabeledContent("Result", value: NetworkMetrics.summary(for: entry))
                    if case .failure(let message) = entry.outcome {
                        Text(message)
                            .foregroundStyle(.red)
                            .textSelection(.enabled)
                    }
                }
                HeadersSection(title: "Request Headers", headers: entry.requestHeaders)
                HeadersSection(title: "Response Headers", headers: entry.responseHeaders)
                if let body = entry.bodyText {
                    Section {
                        Text(body)
                            .font(.caption.monospaced())
                            .textSelection(.enabled)
                    } header: {
                        Text("Response Body")
                    } footer: {
                        if case .response(_, _, _, true) = entry.outcome {
                            Text("Only the first \(NetworkLog.defaultMaximumBodySize / 1024) KB is shown.")
                        }
                    }
                }
            }
            .navigationTitle(entry.url.path())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(didCopy ? "Copied" : "Copy as cURL", systemImage: didCopy ? "checkmark" : "doc.on.doc") {
                        UIPasteboard.general.string = entry.curlCommand
                        didCopy = true
                    }
                    .accessibilityIdentifier("copyCurlButton")
                }
            }
        }
    }

    private struct HeadersSection: View {
        let title: LocalizedStringKey
        let headers: [String: String]

        var body: some View {
            if !headers.isEmpty {
                Section(title) {
                    ForEach(headers.sorted(by: { $0.key < $1.key }), id: \.key) { name, value in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(name).font(.caption.weight(.semibold))
                            Text(value).font(.caption.monospaced()).foregroundStyle(.secondary)
                        }
                        .textSelection(.enabled)
                    }
                }
            }
        }
    }

    private enum NetworkMetrics {
        /// "128 ms · 4.2 KB", or "Waiting…" while the request runs.
        static func summary(for entry: NetworkLogEntry) -> String {
            guard let duration = entry.duration else { return String(localized: "Waiting…") }
            var parts = [duration.formatted(.units(allowed: [.seconds, .milliseconds], width: .abbreviated))]
            if let size = entry.responseSize {
                parts.append(Int64(size).formatted(.byteCount(style: .file)))
            }
            return parts.joined(separator: " · ")
        }
    }

    #Preview(traits: .sampleLibrary) {
        DeveloperMenuView()
    }
#endif

#if DEBUG
    import Foundation

    extension NetworkLog {
        /// A log with a successful search and a rate-limited request, for previews and UI tests.
        static func sample() -> NetworkLog {
            let log = NetworkLog()
            let base = URL(string: "https://api.tvmaze.com")!
            let started = Date.now.addingTimeInterval(-30)
            log.record(
                NetworkLogEntry(
                    startedAt: started,
                    method: "GET",
                    url: base.appending(path: "shows/1001").appending(queryItems: [
                        URLQueryItem(name: "embed[]", value: "seasons")
                    ]),
                    requestHeaders: ["Accept": "application/json"],
                    duration: .milliseconds(85),
                    outcome: .response(
                        statusCode: 429, headers: ["Retry-After": "2"], body: Data(), isBodyTruncated: false),
                    responseSize: 0
                )
            )
            log.record(
                NetworkLogEntry(
                    startedAt: started.addingTimeInterval(5),
                    method: "GET",
                    url: base.appending(path: "search/shows").appending(queryItems: [
                        URLQueryItem(name: "q", value: "northern lights")
                    ]),
                    requestHeaders: ["Accept": "application/json"],
                    duration: .milliseconds(142),
                    outcome: .response(
                        statusCode: 200,
                        headers: ["Content-Type": "application/json; charset=UTF-8"],
                        body: Data(#"[{"score":0.9,"show":{"id":1001,"name":"Northern Lights"}}]"#.utf8),
                        isBodyTruncated: false
                    ),
                    responseSize: 58
                )
            )
            return log
        }
    }
#endif

#if DEBUG
    import TrackerWidgetUI

    /// The widgets as they look with the current library, for checking their design.
    struct WidgetPreviewView: View {
        @Environment(ShowLibrary.self) private var library

        var body: some View {
            let snapshot = library.widgetSnapshot(now: .now)
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    frame("Small", id: "smallWidgetPreview", width: 170, height: 170) { layout(.small, snapshot) }
                    frame("Medium", id: "mediumWidgetPreview", width: 364, height: 170) { layout(.medium, snapshot) }
                    frame("Lock Screen", id: "lockScreenWidgetPreview", width: 172, height: 76, dark: true) {
                        layout(.rectangular, snapshot)
                    }
                    frame("Inline", id: "inlineWidgetPreview", width: 300, height: 24, dark: true) {
                        layout(.inline, snapshot)
                    }
                }
                .padding()
            }
            .navigationTitle("Widget Preview")
            .navigationBarTitleDisplayMode(.inline)
        }

        private func layout(_ layout: UpNextLayout, _ snapshot: WidgetSnapshot) -> some View {
            UpNextView(items: snapshot.items, now: .now, layout: layout) { _ in
                Image(systemName: "checkmark.circle").font(.title3).foregroundStyle(.tint)
            }
        }

        private func frame<Content: View>(
            _ title: LocalizedStringKey,
            id: String,
            width: CGFloat,
            height: CGFloat,
            dark: Bool = false,
            @ViewBuilder content: () -> Content
        ) -> some View {
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                content()
                    .padding(dark ? 8 : 16)
                    .frame(width: width, height: height)
                    .background(
                        dark ? AnyShapeStyle(.black) : AnyShapeStyle(.background),
                        in: .rect(cornerRadius: dark ? 12 : 22)
                    )
                    .foregroundStyle(dark ? .white : .primary)
                    .environment(\.colorScheme, dark ? .dark : .light)
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier(id)
                    .shadow(color: .black.opacity(0.12), radius: 8, y: 2)
            }
        }
    }
#endif
