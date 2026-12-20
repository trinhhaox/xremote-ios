import Foundation

/// HTTP side of the protocol. The access cookie is sent by hand so nothing is written to shared cookie storage.
public actor HostClient {
    public let address: HostAddress
    private let session: URLSession
    private var token: String?

    private struct ErrorBody: Decodable {
        let error: String?
        let code: String?
    }

    public init(address: HostAddress, token: String? = nil, configuration: URLSessionConfiguration = .ephemeral) {
        self.address = address
        self.token = token
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = 12
        configuration.waitsForConnectivity = false
        session = URLSession(configuration: configuration, delegate: RedirectBlocker(), delegateQueue: nil)
    }

    deinit { session.finishTasksAndInvalidate() }

    /// Signs in on a direct connection and returns the token to store in the Keychain.
    public func signIn(code: String) async throws -> String {
        let code = AccessToken.normalize(code)
        let (_, response) = try await send("POST", "/api/auth", body: JSONEncoder().encode(["token": code]))
        let cookie = Self.accessCookie(in: response) ?? code
        token = cookie
        return cookie
    }

    public func device(timeout: TimeInterval = 5) async throws -> HostDevice {
        let device: HostDevice = try await decode("GET", "/api/device", timeout: timeout)
        guard device.isSupported else { throw HostError.unsupportedHost }
        return device
    }

    public func status() async throws -> HostStatus { try await decode("GET", "/api/status") }

    public func open(_ offer: OfferRequest) async throws -> OfferAnswer {
        try await decode("POST", "/api/offer", body: JSONEncoder().encode(offer), timeout: 20)
    }

    public func close(session id: String) async throws {
        _ = try await send("DELETE", try Self.path(session: id), timeout: 5)
    }

    public func changeDisplay(session id: String, to displayID: String) async throws {
        let body = try JSONEncoder().encode(DisplayChange(displayId: displayID))
        _ = try await send("POST", try Self.path(session: id) + "/display", body: body)
    }

    public func changeStream(session id: String, fps: Int, maxBitrateMbps: Int?) async throws {
        let body = try JSONEncoder().encode(StreamChange(fps: fps, maxBitrateMbps: maxBitrateMbps))
        _ = try await send("POST", try Self.path(session: id) + "/stream", body: body)
    }

    public func setClipboard(_ text: String) async throws {
        _ = try await send("POST", "/api/clipboard", body: JSONEncoder().encode(["text": text]))
    }

    public func clipboard() async throws -> String {
        struct Reply: Decodable { let text: String? }
        let reply: Reply = try await decode("GET", "/api/clipboard")
        return reply.text ?? ""
    }

    /// Asks this computer to wake another one on its own network. Success means the packet was sent.
    public func wake(_ target: WakeTarget) async throws {
        _ = try await send("POST", "/api/wake", body: JSONEncoder().encode(target))
    }

    // MARK: Files

    /// Saves the file in the computer's Downloads folder and returns the name it was given there.
    public func upload(
        _ file: URL, name: String, progress: @escaping @Sendable (Double) -> Void
    ) async throws -> UploadedFile {
        let encoded = name.addingPercentEncoding(withAllowedCharacters: .headerSafe) ?? "file"
        var request = try makeRequest("POST", "/api/files/upload", timeout: 60)
        request.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
        request.setValue(encoded, forHTTPHeaderField: "X-Filename")
        request.setValue("downloads", forHTTPHeaderField: "X-Destination")
        let (data, response) = try await perform {
            try await session.upload(for: request, fromFile: file, delegate: ProgressWatcher(progress))
        }
        guard (200..<300).contains(response.statusCode) else { throw Self.error(from: data, response) }
        guard let saved = try? JSONDecoder().decode(UploadedFile.self, from: data) else { throw HostError.unsupportedHost }
        return saved
    }

    /// Downloads into `folder`, which must exist and belong to the caller.
    public func download(
        _ file: RemoteFile, to folder: URL, progress: @escaping @Sendable (Double) -> Void
    ) async throws -> URL {
        let token = file.token.addingPercentEncoding(withAllowedCharacters: .headerSafe) ?? ""
        let request = try makeRequest("GET", "/api/files/download?token=\(token)", timeout: 60)
        let (temporary, response) = try await perform {
            try await session.download(for: request, delegate: ProgressWatcher(progress))
        }
        guard (200..<300).contains(response.statusCode) else {
            try? FileManager.default.removeItem(at: temporary)
            throw Self.error(from: Data(), response)
        }
        let destination = folder.appending(path: file.safeName)
        try FileManager.default.moveItem(at: temporary, to: destination)
        return destination
    }

    // MARK: Requests

    private static func path(session id: String) throws -> String {
        guard let safe = id.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(.init(charactersIn: "-_")))
        else { throw HostError.notFound }
        return "/api/sessions/\(safe)"
    }

    private func decode<T: Decodable>(
        _ method: String, _ path: String, body: Data? = nil, timeout: TimeInterval? = nil
    ) async throws -> T {
        let (data, response) = try await send(method, path, body: body, timeout: timeout)
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            // A page that is not JSON, or JSON of another shape, means this is some other server.
            throw response.statusCode == 200 ? HostError.unsupportedHost : HostError.rejected(status: response.statusCode, message: nil)
        }
    }

    private func send(
        _ method: String, _ path: String, body: Data? = nil, timeout: TimeInterval? = nil
    ) async throws -> (Data, HTTPURLResponse) {
        var request = try makeRequest(method, path, timeout: timeout)
        if let body {
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let (data, response) = try await perform { try await session.data(for: request) }
        guard (200..<300).contains(response.statusCode) else { throw Self.error(from: data, response) }
        return (data, response)
    }

    private func makeRequest(_ method: String, _ path: String, timeout: TimeInterval?) throws -> URLRequest {
        guard let url = address.url(path: path) else { throw HostError.unreachable }
        var request = URLRequest(url: url)
        request.httpMethod = method
        if let timeout { request.timeoutInterval = timeout }
        if method != "GET" { request.setValue(address.origin, forHTTPHeaderField: "Origin") }
        if let token, address.mode == .direct { request.setValue("tr_direct=\(token)", forHTTPHeaderField: "Cookie") }
        return request
    }

    private func perform<T>(_ transfer: () async throws -> (T, URLResponse)) async throws -> (T, HTTPURLResponse) {
        do {
            let (value, response) = try await transfer()
            guard let http = response as? HTTPURLResponse else { throw HostError.unreachable }
            return (value, http)
        } catch let error as URLError {
            throw error.code == .cancelled ? CancellationError() : HostError.unreachable
        }
    }

    private static func error(from data: Data, _ response: HTTPURLResponse) -> HostError {
        let body = try? JSONDecoder().decode(ErrorBody.self, from: data)
        let retryAfter = response.value(forHTTPHeaderField: "Retry-After").flatMap(Int.init)
        return switch response.statusCode {
        case 401: .authRequired
        case 404: .notFound
        case 409 where body?.code == "reverse-control": .reverseControl
        case 429: .tooManyAttempts(retryAfter: retryAfter)
        case 503: .busy(retryAfter: retryAfter)
        default: .rejected(status: response.statusCode, message: body?.error)
        }
    }

    private static func accessCookie(in response: HTTPURLResponse) -> String? {
        guard let header = response.value(forHTTPHeaderField: "Set-Cookie"),
              let pair = header.split(separator: ";").first, pair.hasPrefix("tr_direct=") else { return nil }
        let value = pair.dropFirst("tr_direct=".count)
        return value.isEmpty ? nil : String(value)
    }
}

/// The protocol has no redirects for `/api`, so following one could only leak the access cookie.
private class RedirectBlocker: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    func urlSession(
        _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest
    ) async -> URLRequest? { nil }
}

private final class ProgressWatcher: RedirectBlocker, @unchecked Sendable {
    private let report: @Sendable (Double) -> Void
    private var observation: NSKeyValueObservation?

    init(_ report: @escaping @Sendable (Double) -> Void) { self.report = report }

    func urlSession(_ session: URLSession, didCreateTask task: URLSessionTask) {
        observation = task.progress.observe(\.fractionCompleted) { [report] progress, _ in report(progress.fractionCompleted) }
    }
}

private extension CharacterSet {
    static let headerSafe = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
}
