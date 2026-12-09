import Foundation

public enum FetchError: Error, LocalizedError, Sendable {
    case blocked(String)
    case http(Int)
    case network(String)
    case timeout
    case parse(String)

    public var errorDescription: String? {
        switch self {
        case .blocked(let why): return "Blocked by site (\(why))"
        case .http(let c): return "HTTP \(c)"
        case .network(let m): return m
        case .timeout: return "Timed out"
        case .parse(let m): return "Could not read page: \(m)"
        }
    }
}

/// Minimal HTTP client tuned for fetching store search pages reliably.
public final class HTTPClient: Sendable {
    public static let shared = HTTPClient()

    private let session: URLSession
    private static let userAgents = [
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36",
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.2 Safari/605.1.15",
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10.15; rv:133.0) Gecko/20100101 Firefox/133.0",
    ]

    public init(timeout: TimeInterval = 9) {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = timeout
        cfg.timeoutIntervalForResource = timeout + 3
        cfg.httpMaximumConnectionsPerHost = 4
        cfg.requestCachePolicy = .reloadIgnoringLocalCacheData
        cfg.httpCookieAcceptPolicy = .always
        cfg.httpShouldSetCookies = true
        session = URLSession(configuration: cfg)
    }

    /// Fetches HTML; retries once (with a different browser identity) on network errors, 5xx, 429 and soft blocks.
    public func html(_ url: URL, acceptLanguage: String, blockMarkers: [String] = [], attempts: Int = 2) async throws -> String {
        let data = try await fetch(url, acceptLanguage: acceptLanguage, accept: "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8",
                                   blockMarkers: blockMarkers, attempts: attempts)
        guard let html = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
            throw FetchError.parse("not text")
        }
        return html
    }

    /// Fetches and decodes a JSON API response.
    public func json(_ url: URL, acceptLanguage: String = "ro-RO,ro;q=0.9,en;q=0.8", attempts: Int = 2) async throws -> Any {
        let data = try await fetch(url, acceptLanguage: acceptLanguage, accept: "application/json", blockMarkers: [], attempts: attempts)
        do { return try JSONSerialization.jsonObject(with: data) } catch { throw FetchError.parse("bad JSON") }
    }

    private func fetch(_ url: URL, acceptLanguage: String, accept: String, blockMarkers: [String], attempts: Int) async throws -> Data {
        var lastError: Error = FetchError.network("unknown")
        for attempt in 0..<max(1, attempts) {
            try Task.checkCancellation()
            if attempt > 0 { try await Task.sleep(for: .milliseconds(700)) }
            do {
                return try await fetchOnce(url, acceptLanguage: acceptLanguage, accept: accept,
                                           ua: Self.userAgents[attempt % Self.userAgents.count], blockMarkers: blockMarkers)
            } catch let e as FetchError {
                lastError = e
                if case .http(let code) = e, code < 500, code != 429, code != 403, code != 202 { throw e }
            } catch is CancellationError {
                throw CancellationError()
            } catch let e as URLError {
                if e.code == .cancelled { throw CancellationError() }
                lastError = e.code == .timedOut ? FetchError.timeout : FetchError.network(e.localizedDescription)
            } catch {
                lastError = FetchError.network(error.localizedDescription)
            }
        }
        throw lastError
    }

    private func fetchOnce(_ url: URL, acceptLanguage: String, accept: String, ua: String, blockMarkers: [String]) async throws -> Data {
        var req = URLRequest(url: url)
        req.setValue(ua, forHTTPHeaderField: "User-Agent")
        req.setValue(accept, forHTTPHeaderField: "Accept")
        req.setValue(acceptLanguage, forHTTPHeaderField: "Accept-Language")
        req.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
        let (data, resp) = try await session.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        if code == 403 || code == 429 || code == 202 || code == 503 {
            throw FetchError.blocked("HTTP \(code)")
        }
        guard (200..<300).contains(code) else { throw FetchError.http(code) }
        if !blockMarkers.isEmpty {
            let head = String(decoding: data.prefix(200_000), as: UTF8.self).lowercased()
            for marker in blockMarkers where head.contains(marker) { throw FetchError.blocked("captcha") }
        }
        return data
    }
}
