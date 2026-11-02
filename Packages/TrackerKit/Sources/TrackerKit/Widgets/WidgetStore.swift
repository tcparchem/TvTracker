import Foundation

/// Reads and writes the widget snapshot and the changes the widgets ask the app to make, in a
/// folder both processes can reach.
public struct WidgetStore: Sendable {
    /// A change made in a widget that the app applies the next time it runs.
    public enum Command: Codable, Equatable, Sendable {
        case markWatched(showID: Int, episodeID: Int)
    }

    public static let appGroupIdentifier = "group.com.trevor.TvTracker"

    private let directory: URL

    public init(directory: URL) {
        self.directory = directory
    }

    /// The store in the App Group folder, or `nil` if the app group isn't available.
    public static func shared() -> WidgetStore? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupIdentifier)
            .map { WidgetStore(directory: $0) }
    }

    private var snapshotURL: URL { directory.appending(path: "widget-snapshot.json") }
    private var commandsURL: URL { directory.appending(path: "widget-commands.json") }

    public func readSnapshot() -> WidgetSnapshot? {
        read(WidgetSnapshot.self, at: snapshotURL)
    }

    public func write(_ snapshot: WidgetSnapshot) throws {
        try write(snapshot, to: snapshotURL)
    }

    /// Marks an episode watched from a widget: hides it from the snapshot right away and queues the
    /// change for the app.
    public func markWatched(showID: Int, episodeID: Int) throws {
        if var snapshot = readSnapshot() {
            snapshot.removeEpisode(episodeID, of: showID)
            try write(snapshot)
        }
        var commands = read([Command].self, at: commandsURL) ?? []
        commands.append(.markWatched(showID: showID, episodeID: episodeID))
        try write(commands, to: commandsURL)
    }

    /// The queued commands, removing them from the queue.
    public func takeCommands() -> [Command] {
        let commands = read([Command].self, at: commandsURL) ?? []
        try? FileManager.default.removeItem(at: commandsURL)
        return commands
    }

    private func read<Value: Decodable>(_ type: Value.Type, at url: URL) -> Value? {
        var value: Value?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: nil) { url in
            value = (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode(Value.self, from: $0) }
        }
        return value
    }

    private func write<Value: Encodable>(_ value: Value, to url: URL) throws {
        let data = try JSONEncoder().encode(value)
        var writeError: (any Error)?
        var coordinationError: NSError?
        NSFileCoordinator().coordinate(writingItemAt: url, options: .forReplacing, error: &coordinationError) { url in
            do {
                try data.write(to: url, options: .atomic)
            } catch {
                writeError = error
            }
        }
        if let error = coordinationError ?? writeError { throw error }
    }
}
