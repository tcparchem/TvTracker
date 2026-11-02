import Foundation
import Observation

/// One HTTP request and its result, as shown in the developer menu.
public struct NetworkLogEntry: Identifiable, Equatable, Sendable {
    public enum Outcome: Equatable, Sendable {
        /// The request hasn't finished yet.
        case pending
        case response(statusCode: Int, headers: [String: String], body: Data, isBodyTruncated: Bool)
        /// The request failed before an HTTP response arrived.
        case failure(String)
    }

    public let id: UUID
    public let startedAt: Date
    public let method: String
    public let url: URL
    public let requestHeaders: [String: String]
    public var duration: Duration?
    public var outcome: Outcome

    public init(
        id: UUID = UUID(),
        startedAt: Date,
        method: String,
        url: URL,
        requestHeaders: [String: String],
        duration: Duration? = nil,
        outcome: Outcome = .pending,
        responseSize: Int? = nil
    ) {
        self.id = id
        self.startedAt = startedAt
        self.method = method
        self.url = url
        self.requestHeaders = requestHeaders
        self.duration = duration
        self.outcome = outcome
        self.responseSize = responseSize
    }

    public var statusCode: Int? {
        if case .response(let statusCode, _, _, _) = outcome { statusCode } else { nil }
    }

    /// `true` for transport errors and HTTP 4xx or 5xx responses.
    public var isFailure: Bool {
        switch outcome {
        case .pending: false
        case .failure: true
        case .response(let statusCode, _, _, _): statusCode >= 400
        }
    }

    public var responseHeaders: [String: String] {
        if case .response(_, let headers, _, _) = outcome { headers } else { [:] }
    }

    /// The response size in bytes, as received (before any truncation).
    public private(set) var responseSize: Int?

    /// The response body as text, with JSON indented.
    public var bodyText: String? {
        guard case .response(_, _, let body, _) = outcome, !body.isEmpty else { return nil }
        let text = String(decoding: body, as: UTF8.self)
        return (try? JSONSerialization.jsonObject(with: body)) != nil ? JSONText.indented(text) : text
    }

    /// A `curl` command that repeats the request, for use in a terminal.
    public var curlCommand: String {
        var parts = ["curl"]
        if method != "GET" { parts.append("-X \(method)") }
        for (name, value) in requestHeaders.sorted(by: { $0.key < $1.key }) {
            parts.append("-H \(Self.shellQuoted("\(name): \(value)"))")
        }
        parts.append(Self.shellQuoted(url.absoluteString))
        return parts.joined(separator: " ")
    }

    mutating func finish(with outcome: Outcome, size: Int?, duration: Duration) {
        self.outcome = outcome
        self.responseSize = size
        self.duration = duration
    }

    private static func shellQuoted(_ text: String) -> String {
        "'" + text.replacing("'", with: "'\\''") + "'"
    }
}

enum JSONText {
    /// Indents valid JSON text without parsing values, so numbers and key order stay exactly as sent.
    static func indented(_ json: String, indent: String = "  ") -> String {
        var output = ""
        var depth = 0
        var isInString = false
        var isEscaped = false
        func newline() { output += "\n" + String(repeating: indent, count: depth) }

        for character in json {
            if isInString {
                output.append(character)
                if isEscaped {
                    isEscaped = false
                } else if character == "\\" {
                    isEscaped = true
                } else if character == "\"" {
                    isInString = false
                }
                continue
            }
            switch character {
            case "\"":
                isInString = true
                output.append(character)
            case "{", "[":
                output.append(character)
                depth += 1
                newline()
            case "}", "]":
                depth = max(0, depth - 1)
                // Keep empty containers on one line.
                if let last = output.last(where: { !$0.isWhitespace }), last == "{" || last == "[" {
                    while output.last?.isWhitespace == true { output.removeLast() }
                } else {
                    newline()
                }
                output.append(character)
            case ",":
                output.append(character)
                newline()
            case ":":
                output += ": "
            case _ where character.isWhitespace:
                break
            default:
                output.append(character)
            }
        }
        return output
    }
}

/// An in-memory list of recent HTTP requests, newest first. Nothing is written to disk.
@MainActor
@Observable
public final class NetworkLog {
    public static let defaultCapacity = 200
    public static let defaultMaximumBodySize = 256 * 1024

    public private(set) var entries: [NetworkLogEntry] = []

    @ObservationIgnored private let capacity: Int
    @ObservationIgnored private let maximumBodySize: Int

    public init(capacity: Int = NetworkLog.defaultCapacity, maximumBodySize: Int = NetworkLog.defaultMaximumBodySize) {
        self.capacity = max(1, capacity)
        self.maximumBodySize = max(0, maximumBodySize)
    }

    /// Records the start of a request and returns its entry's identifier.
    public func begin(_ request: URLRequest, at date: Date) -> UUID {
        let entry = NetworkLogEntry(
            startedAt: date,
            method: request.httpMethod ?? "GET",
            url: request.url ?? URL(string: "about:blank")!,
            requestHeaders: Self.redacted(request.allHTTPHeaderFields ?? [:])
        )
        record(entry)
        return entry.id
    }

    /// Records the response of a request started with `begin(_:at:)`.
    public func finish(_ id: UUID, response: URLResponse, data: Data, duration: Duration) {
        let outcome: NetworkLogEntry.Outcome
        if let http = response as? HTTPURLResponse {
            var headers: [String: String] = [:]
            for (name, value) in http.allHeaderFields {
                headers[String(describing: name)] = String(describing: value)
            }
            outcome = .response(
                statusCode: http.statusCode,
                headers: headers,
                body: data.prefix(maximumBodySize),
                isBodyTruncated: data.count > maximumBodySize
            )
        } else {
            outcome = .failure(String(localized: "The response wasn't an HTTP response.", bundle: .module))
        }
        update(id) { $0.finish(with: outcome, size: data.count, duration: duration) }
    }

    /// Records a request started with `begin(_:at:)` that failed without a response.
    public func finish(_ id: UUID, error: any Error, duration: Duration) {
        let message =
            (error as? URLError).map { "\($0.localizedDescription) (URLError \($0.code.rawValue))" }
            ?? String(describing: error)
        update(id) { $0.finish(with: .failure(message), size: nil, duration: duration) }
    }

    /// Adds a finished entry, such as sample data for previews.
    public func record(_ entry: NetworkLogEntry) {
        entries.insert(entry, at: 0)
        if entries.count > capacity { entries.removeLast(entries.count - capacity) }
    }

    /// Headers that hold secrets, such as API tokens, which the log must not show.
    static let secretHeaders: Set<String> = ["authorization"]

    static func redacted(_ headers: [String: String]) -> [String: String] {
        headers.reduce(into: [:]) { result, header in
            result[header.key] = secretHeaders.contains(header.key.lowercased()) ? "<redacted>" : header.value
        }
    }

    public func clear() {
        entries.removeAll()
    }

    private func update(_ id: UUID, _ change: (inout NetworkLogEntry) -> Void) {
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
        change(&entries[index])
    }
}

/// An `HTTPClient` that records every request it forwards in a `NetworkLog`.
public struct NetworkRecorder: HTTPClient {
    private let base: any HTTPClient
    private let log: NetworkLog

    public init(wrapping base: any HTTPClient, log: NetworkLog) {
        self.base = base
        self.log = log
    }

    public func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        let id = await log.begin(request, at: .now)
        let start = ContinuousClock.now
        do {
            let (data, response) = try await base.data(for: request)
            await log.finish(id, response: response, data: data, duration: start.duration(to: .now))
            return (data, response)
        } catch {
            await log.finish(id, error: error, duration: start.duration(to: .now))
            throw error
        }
    }
}
