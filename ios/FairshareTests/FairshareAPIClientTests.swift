// Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
// SPDX-License-Identifier: GPL-3.0-only

import XCTest
@testable import Fairshare

final class InMemoryTokenStore: TokenStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var token: String?

    init(token: String? = nil) {
        self.token = token
    }

    func loadToken() -> String? {
        lock.withLock { token }
    }

    func saveToken(_ token: String) {
        lock.withLock { self.token = token }
    }

    func clearToken() {
        lock.withLock { self.token = nil }
    }
}

final class MockHTTPTransport: HTTPTransport, @unchecked Sendable {
    typealias Handler = @Sendable (URLRequest) throws -> (Data, HTTPURLResponse)

    private let lock = NSLock()
    private let handler: Handler
    private(set) var recordedRequests: [URLRequest] = []
    private(set) var clearedCookieURLs: [URL] = []

    init(handler: @escaping Handler) {
        self.handler = handler
    }

    func data(for request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        lock.withLock { recordedRequests.append(request) }
        return try handler(request)
    }

    func clearCookies(for baseURL: URL) {
        lock.withLock { clearedCookieURLs.append(baseURL) }
    }
}

final class FairshareAPIClientTests: XCTestCase {
    private let baseURL = URL(string: "http://localhost:8080")!

    func testLoginSavesTokenAndOmitsAuthorizationHeader() async throws {
        let tokenStore = InMemoryTokenStore(token: "stale-token")
        let transport = MockHTTPTransport { request in
            XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
            XCTAssertEqual(request.url?.path, "/api/auth/login")
            let data = Data(#"{"token":"fresh-jwt"}"#.utf8)
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 200,
                httpVersion: nil,
                headerFields: nil
            )!
            return (data, response)
        }

        let client = FairshareAPIClient(baseURL: baseURL, transport: transport, tokenStore: tokenStore)
        let auth = try await client.login(username: "alex", password: "secret")

        XCTAssertEqual(auth.token, "fresh-jwt")
        XCTAssertEqual(tokenStore.loadToken(), "fresh-jwt")
    }

    func testRetriesOnceAfterRefreshingTokenOn401() async throws {
        let tokenStore = InMemoryTokenStore(token: "expired-jwt")
        let transport = MockHTTPTransport { request in
            let path = request.url?.path ?? ""
            if path == "/api/auth/refresh" {
                let data = Data(#"{"token":"refreshed-jwt"}"#.utf8)
                let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
                return (data, response)
            }
            if path == "/api/auth/me" {
                let authHeader = request.value(forHTTPHeaderField: "Authorization")
                if authHeader == "Bearer expired-jwt" {
                    let response = HTTPURLResponse(
                        url: request.url!,
                        statusCode: 401,
                        httpVersion: nil,
                        headerFields: ["X-Request-ID": "req-1"]
                    )!
                    return (Data(), response)
                }
                if authHeader == "Bearer refreshed-jwt" {
                    let data = Data(#"{"username":"alex","name":"Alex"}"#.utf8)
                    let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
                    return (data, response)
                }
            }
            XCTFail("Unexpected request: \(path)")
            throw APIError.invalidURL
        }

        let client = FairshareAPIClient(baseURL: baseURL, transport: transport, tokenStore: tokenStore)
        let user = try await client.fetchCurrentUser()

        XCTAssertEqual(user, AuthUserResponse(username: "alex", name: "Alex"))
        XCTAssertEqual(tokenStore.loadToken(), "refreshed-jwt")
        XCTAssertEqual(transport.recordedRequests.map { $0.url?.path }, [
            "/api/auth/me",
            "/api/auth/refresh",
            "/api/auth/me",
        ])
    }

    func testExtractsBackendErrorMessageAndRequestID() async {
        let tokenStore = InMemoryTokenStore()
        let transport = MockHTTPTransport { request in
            let data = Data(#"{"message":"Invalid credentials"}"#.utf8)
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 400,
                httpVersion: nil,
                headerFields: ["X-Request-ID": "abc-123"]
            )!
            return (data, response)
        }

        let client = FairshareAPIClient(baseURL: baseURL, transport: transport, tokenStore: tokenStore)
        do {
            _ = try await client.login(username: "alex", password: "wrong")
            XCTFail("Expected login to fail")
        } catch let error as APIError {
            XCTAssertEqual(
                error,
                .httpError(
                    statusCode: 400,
                    message: "Invalid credentials",
                    method: "POST",
                    path: "/api/auth/login",
                    requestId: "abc-123"
                )
            )
            XCTAssertTrue(error.localizedDescription.contains("Invalid credentials"))
            XCTAssertTrue(error.localizedDescription.contains("abc-123"))
        } catch {
            XCTFail("Unexpected error type: \(error)")
        }
    }

    func testSubpathBaseURLBuildsCorrectAPIPath() async throws {
        let subpathBase = URL(string: "https://example.com/fairshare")!
        let tokenStore = InMemoryTokenStore(token: "jwt")
        let transport = MockHTTPTransport { request in
            XCTAssertEqual(request.url?.absoluteString, "https://example.com/fairshare/api/auth/me")
            let data = Data(#"{"username":"alex","name":"Alex"}"#.utf8)
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (data, response)
        }

        let client = FairshareAPIClient(baseURL: subpathBase, transport: transport, tokenStore: tokenStore)
        let user = try await client.fetchCurrentUser()
        XCTAssertEqual(user.username, "alex")
    }
}
