import Foundation
import Testing
@testable import RemoteCore

/// Answers requests in-process and records them.
private final class StubHost: URLProtocol, @unchecked Sendable {
    struct Reply { var status = 200; var headers: [String: String] = [:]; var body = "{}" }
    nonisolated(unsafe) static var replies: [String: Reply] = [:]
    nonisolated(unsafe) static var requests: [URLRequest] = []

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
        Self.requests.append(request)
        guard let url = request.url, let reply = Self.replies[url.path],
              let response = HTTPURLResponse(url: url, statusCode: reply.status, httpVersion: nil, headerFields: reply.headers)
        else {
            client?.urlProtocol(self, didFailWithError: URLError(.cannotConnectToHost))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(reply.body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}

@Suite(.serialized) struct HostClientTests {
    private let address = HostAddress(mode: .direct, host: "192.168.1.20", port: 7444)

    private func client(_ replies: [String: StubHost.Reply], token: String? = nil) -> HostClient {
        StubHost.replies = replies
        StubHost.requests = []
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubHost.self]
        return HostClient(address: address, token: token, configuration: configuration)
    }

    @Test func signInKeepsCookieForLaterRequests() async throws {
        let client = client([
            "/api/auth": .init(headers: ["Set-Cookie": "tr_direct=7K3QXD; HttpOnly; Path=/"], body: #"{"ok":true}"#),
            "/api/device": .init(body: #"{"service":"tailremote","name":"Mac"}"#)
        ])
        #expect(try await client.signIn(code: "7k3-qxd") == "7K3QXD")
        #expect(try await client.device().name == "Mac")
        #expect(StubHost.requests[0].value(forHTTPHeaderField: "Origin") == "http://192.168.1.20:7444")
        #expect(StubHost.requests[1].value(forHTTPHeaderField: "Cookie") == "tr_direct=7K3QXD")
    }

    @Test func statusCodesBecomeErrors() async {
        let cases: [(StubHost.Reply, HostError)] = [
            (.init(status: 401), .authRequired), (.init(status: 404), .notFound),
            (.init(status: 409, body: #"{"code":"reverse-control"}"#), .reverseControl),
            (.init(status: 409, body: #"{"error":"Same device"}"#), .rejected(status: 409, message: "Same device")),
            (.init(status: 429, headers: ["Retry-After": "30"]), .tooManyAttempts(retryAfter: 30)),
            (.init(status: 503, headers: ["Retry-After": "5"]), .busy(retryAfter: 5)),
            (.init(body: "<html>router</html>"), .unsupportedHost),
            (.init(body: #"{"service":"other","name":"x"}"#), .unsupportedHost)
        ]
        for (reply, expected) in cases {
            let client = client(["/api/device": reply])
            await #expect(throws: expected) { try await client.device() }
        }
    }

    @Test func uploadNamesTheFileSafely() async throws {
        let file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try Data("xin chào".utf8).write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        let client = client(["/api/files/upload": .init(body: #"{"name":"Ảnh 1.txt","path":"Ảnh 1.txt","size":9}"#)])
        #expect(try await client.upload(file, name: "Ảnh 1.txt") { _ in }.size == 9)
        let request = try #require(StubHost.requests.last)
        #expect(request.value(forHTTPHeaderField: "X-Filename")?.removingPercentEncoding == "Ảnh 1.txt")
        #expect(request.value(forHTTPHeaderField: "X-Filename")?.allSatisfy(\.isASCII) == true)
        #expect(request.value(forHTTPHeaderField: "Origin") == address.origin)
    }

    @Test func downloadStaysInsideTheFolder() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let client = client(["/api/files/download": .init(body: "data")])
        let saved = try await client.download(RemoteFile(name: "../../a b.txt", size: 4, token: "t&x=1"), to: folder) { _ in }
        #expect(saved.deletingLastPathComponent().standardizedFileURL == folder.standardizedFileURL)
        #expect(try String(contentsOf: saved, encoding: .utf8) == "data")
        #expect(StubHost.requests.last?.url?.query() == "token=t%26x%3D1")
        await #expect(throws: HostError.notFound) {
            StubHost.replies = ["/api/files/download": .init(status: 404)]
            _ = try await client.download(RemoteFile(name: "x", size: 1, token: "old"), to: folder) { _ in }
        }
    }

    @Test func missingHostIsUnreachable() async {
        let client = client([:])
        await #expect(throws: HostError.unreachable) { try await client.status() }
    }
}
