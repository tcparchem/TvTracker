import Foundation
import Testing

@testable import TrackerKit

@MainActor
@Suite("Network log")
struct NetworkLogTests {
    private let url = URL(string: "https://api.tvmaze.com/search/shows?q=severance")!

    private var request: URLRequest {
        var request = URLRequest(url: url)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return request
    }

    @Test func recordsSuccessfulRequests() async throws {
        let log = NetworkLog()
        let body = Data(#"{"name":"Severance","id":1}"#.utf8)
        let http = MockHTTPClient([.response(status: 200, data: body, headers: ["Content-Type": "application/json"])])

        let (data, _) = try await NetworkRecorder(wrapping: http, log: log).data(for: request)

        #expect(data == body, "The recorder passes the response through")
        let entry = try #require(log.entries.first)
        #expect(log.entries.count == 1)
        #expect(entry.method == "GET")
        #expect(entry.url == url)
        #expect(entry.requestHeaders == ["Accept": "application/json"])
        #expect(entry.statusCode == 200)
        #expect(entry.responseHeaders["Content-Type"] == "application/json")
        #expect(entry.responseSize == body.count)
        #expect(entry.duration != nil)
        #expect(!entry.isFailure)
        #expect(entry.bodyText == "{\n  \"name\": \"Severance\",\n  \"id\": 1\n}")
    }

    @Test func secretHeadersAreRedacted() async throws {
        let log = NetworkLog()
        var request = request
        request.setValue("Bearer secret-token", forHTTPHeaderField: "Authorization")

        _ = try await NetworkRecorder(wrapping: MockHTTPClient([.response(status: 200)]), log: log).data(for: request)

        let entry = try #require(log.entries.first)
        #expect(entry.requestHeaders["Authorization"] == "<redacted>")
        #expect(!entry.curlCommand.contains("secret-token"))
    }

    @Test func httpErrorsAreFailures() async throws {
        let log = NetworkLog()
        let http = MockHTTPClient([.response(status: 429, headers: ["Retry-After": "2"])])

        _ = try await NetworkRecorder(wrapping: http, log: log).data(for: request)

        let entry = try #require(log.entries.first)
        #expect(entry.statusCode == 429)
        #expect(entry.isFailure)
        #expect(entry.bodyText == nil)
    }

    @Test func transportErrorsAreRecordedAndRethrown() async throws {
        let log = NetworkLog()
        let http = MockHTTPClient([.failure(URLError(.notConnectedToInternet))])

        await #expect(throws: URLError.self) {
            try await NetworkRecorder(wrapping: http, log: log).data(for: request)
        }

        let entry = try #require(log.entries.first)
        guard case .failure(let message) = entry.outcome else {
            Issue.record("Expected a failure, got \(entry.outcome)")
            return
        }
        #expect(message.contains("-1009"))
        #expect(entry.isFailure)
        #expect(entry.responseSize == nil)
    }

    @Test func keepsTheNewestEntriesUpToItsCapacity() async throws {
        let log = NetworkLog(capacity: 2)
        let http = MockHTTPClient(Array(repeating: .response(status: 200), count: 3))
        let recorder = NetworkRecorder(wrapping: http, log: log)

        for query in ["a", "b", "c"] {
            _ = try await recorder.data(for: URLRequest(url: URL(string: "https://example.com/?q=\(query)")!))
        }

        #expect(log.entries.map { $0.url.query() } == ["q=c", "q=b"])
        log.clear()
        #expect(log.entries.isEmpty)
    }

    @Test func largeBodiesAreTruncated() async throws {
        let log = NetworkLog(maximumBodySize: 4)
        let http = MockHTTPClient([.response(status: 200, data: Data("abcdefgh".utf8))])

        _ = try await NetworkRecorder(wrapping: http, log: log).data(for: request)

        let entry = try #require(log.entries.first)
        #expect(
            entry.outcome == .response(statusCode: 200, headers: [:], body: Data("abcd".utf8), isBodyTruncated: true))
        #expect(entry.responseSize == 8, "The size is what arrived, not what was kept")
        #expect(entry.bodyText == "abcd")
    }

    @Test func indentationKeepsValuesExactly() {
        let json = #"{"score":0.9,"tags":[],"empty":{},"text":"a, \"b\": {c}","list":[1,2]}"#

        #expect(
            JSONText.indented(json) == """
                {
                  "score": 0.9,
                  "tags": [],
                  "empty": {},
                  "text": "a, \\"b\\": {c}",
                  "list": [
                    1,
                    2
                  ]
                }
                """
        )
    }

    @Test func curlCommandRepeatsTheRequest() {
        let entry = NetworkLogEntry(
            startedAt: .now,
            method: "GET",
            url: URL(string: "https://api.tvmaze.com/search/shows?q=it's")!,
            requestHeaders: ["Accept": "application/json"]
        )

        #expect(
            entry.curlCommand == #"curl -H 'Accept: application/json' 'https://api.tvmaze.com/search/shows?q=it'\''s'"#)
        #expect(entry.outcome == .pending)
        #expect(!entry.isFailure)
    }
}
