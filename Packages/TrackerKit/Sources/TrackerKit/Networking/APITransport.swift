import Foundation

/// Sends GET requests for the API clients, retries rate-limited requests, and decodes JSON.
///
/// Rate-limited requests are retried with exponential backoff, honouring `Retry-After` when the
/// server sends it.
struct APITransport: Sendable {
    let httpClient: any HTTPClient
    let maxAttempts: Int
    let sleep: @Sendable (Duration) async throws -> Void

    init(
        httpClient: any HTTPClient,
        maxAttempts: Int,
        sleep: @escaping @Sendable (Duration) async throws -> Void
    ) {
        self.httpClient = httpClient
        self.maxAttempts = max(1, maxAttempts)
        self.sleep = sleep
    }

    func get<Response: Decodable>(_ request: URLRequest) async throws(CatalogError) -> Response {
        let data = try await send(request)
        do {
            return try JSONDecoder().decode(Response.self, from: data)
        } catch {
            throw .invalidResponse
        }
    }

    private func send(_ request: URLRequest) async throws(CatalogError) -> Data {
        var attempt = 1
        while true {
            let (data, response) = try await perform(request)
            switch response.statusCode {
            case 200..<300:
                return data
            case 404:
                throw .notFound
            case 429 where attempt < maxAttempts:
                do {
                    try await sleep(retryDelay(for: response, attempt: attempt))
                } catch {
                    throw .cancelled
                }
                attempt += 1
            case 429:
                throw .rateLimited
            default:
                throw .server(statusCode: response.statusCode)
            }
        }
    }

    private func perform(_ request: URLRequest) async throws(CatalogError) -> (Data, HTTPURLResponse) {
        do {
            let (data, response) = try await httpClient.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse else { throw CatalogError.invalidResponse }
            return (data, httpResponse)
        } catch let error as CatalogError {
            throw error
        } catch is CancellationError {
            throw .cancelled
        } catch let error as URLError where error.code == .cancelled {
            throw .cancelled
        } catch {
            throw .offline
        }
    }

    private func retryDelay(for response: HTTPURLResponse, attempt: Int) -> Duration {
        if let header = response.value(forHTTPHeaderField: "Retry-After"),
            let seconds = Int(header.trimmingCharacters(in: .whitespaces)), seconds > 0
        {
            return .seconds(min(seconds, 30))
        }
        return .seconds(1 << (attempt - 1))
    }
}
