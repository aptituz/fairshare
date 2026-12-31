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

final class InMemoryRefreshCookieStore: RefreshCookieStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var cookie: StoredRefreshCookie?

    init(cookie: StoredRefreshCookie? = nil) {
        self.cookie = cookie
    }

    func loadCookie() -> StoredRefreshCookie? {
        lock.withLock { cookie }
    }

    func saveCookie(_ cookie: StoredRefreshCookie) {
        lock.withLock { self.cookie = cookie }
    }

    func clearCookie() {
        lock.withLock { self.cookie = nil }
    }
}

final class MockHTTPTransport: HTTPTransport, @unchecked Sendable {
    typealias Handler = @Sendable (URLRequest) throws -> (Data, HTTPURLResponse)

    private let lock = NSLock()
    private let handler: Handler
    private var legacyCookie: StoredRefreshCookie?
    private(set) var recordedRequests: [URLRequest] = []
    private(set) var clearedCookieURLs: [URL] = []

    init(
        legacyCookie: StoredRefreshCookie? = nil,
        handler: @escaping Handler
    ) {
        self.legacyCookie = legacyCookie
        self.handler = handler
    }

    func data(for request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        lock.withLock { recordedRequests.append(request) }
        return try handler(request)
    }

    func clearCookies(for baseURL: URL) {
        lock.withLock {
            clearedCookieURLs.append(baseURL)
            legacyCookie = nil
        }
    }

    func migrateLegacyRefreshCookie(for baseURL: URL) -> StoredRefreshCookie? {
        lock.withLock {
            defer { legacyCookie = nil }
            return legacyCookie
        }
    }
}

private func makeTestURL(_ raw: String) throws -> URL {
    try XCTUnwrap(URL(string: raw))
}

private func makeTestResponse(
    for request: URLRequest,
    statusCode: Int,
    headerFields: [String: String]? = nil
) throws -> HTTPURLResponse {
    let url = try XCTUnwrap(request.url)
    return try XCTUnwrap(
        HTTPURLResponse(
            url: url,
            statusCode: statusCode,
            httpVersion: nil,
            headerFields: headerFields
        )
    )
}

final class FairshareAPIClientTests: XCTestCase {
    private func defaultBaseURL() throws -> URL {
        try makeTestURL("https://fairshare.example.com")
    }

    func testLoginSavesTokenAndRefreshCookieAndOmitsAuthorizationHeader() async throws {
        let baseURL = try defaultBaseURL()
        let tokenStore = InMemoryTokenStore(token: "stale-token")
        let cookieStore = InMemoryRefreshCookieStore()
        let transport = MockHTTPTransport { request in
            XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
            XCTAssertEqual(request.url?.path, "/api/auth/login")
            let data = Data(#"{"token":"fresh-jwt"}"#.utf8)
            let response = try makeTestResponse(
                for: request,
                statusCode: 200,
                headerFields: [
                    "Set-Cookie": "fairshare_refresh=refresh-secret-1; Path=/; Max-Age=3600; HttpOnly; Secure; SameSite=Strict"
                ]
            )
            return (data, response)
        }

        let client = FairshareAPIClient(
            baseURL: baseURL,
            transport: transport,
            tokenStore: tokenStore,
            refreshCookieStore: cookieStore
        )
        let auth = try await client.login(username: "alex", password: "secret")

        XCTAssertEqual(auth.token, "fresh-jwt")
        XCTAssertEqual(tokenStore.loadToken(), "fresh-jwt")
        let savedCookie = cookieStore.loadCookie()
        XCTAssertEqual(savedCookie?.name, "fairshare_refresh")
        XCTAssertEqual(savedCookie?.value, "refresh-secret-1")
        XCTAssertEqual(savedCookie?.host, "fairshare.example.com")
        XCTAssertEqual(savedCookie?.isSecure, true)
    }

    func testRetriesOnceAfterRefreshingTokenOn401AndRotatesRefreshCookie() async throws {
        let baseURL = try defaultBaseURL()
        let tokenStore = InMemoryTokenStore(token: "expired-jwt")
        let cookieStore = InMemoryRefreshCookieStore(
            cookie: StoredRefreshCookie(
                name: "fairshare_refresh",
                value: "old-refresh-token",
                host: "fairshare.example.com",
                isSecure: true,
                expiresAt: Date().addingTimeInterval(3600)
            )
        )
        let transport = MockHTTPTransport { request in
            let path = request.url?.path ?? ""
            if path == "/api/auth/refresh" {
                XCTAssertEqual(request.value(forHTTPHeaderField: "Cookie"), "fairshare_refresh=old-refresh-token")
                let data = Data(#"{"token":"refreshed-jwt"}"#.utf8)
                let response = try makeTestResponse(
                    for: request,
                    statusCode: 200,
                    headerFields: [
                        "Set-Cookie": "fairshare_refresh=rotated-refresh-token; Path=/; Max-Age=3600; HttpOnly; Secure; SameSite=Strict"
                    ]
                )
                return (data, response)
            }
            if path == "/api/auth/me" {
                // Regular API requests must never receive the refresh cookie.
                XCTAssertNil(request.value(forHTTPHeaderField: "Cookie"))
                let authHeader = request.value(forHTTPHeaderField: "Authorization")
                if authHeader == "Bearer expired-jwt" {
                    let response = try makeTestResponse(
                        for: request,
                        statusCode: 401,
                        headerFields: ["X-Request-ID": "req-1"]
                    )
                    return (Data(), response)
                }
                if authHeader == "Bearer refreshed-jwt" {
                    let data = Data(#"{"username":"alex","name":"Alex"}"#.utf8)
                    let response = try makeTestResponse(for: request, statusCode: 200)
                    return (data, response)
                }
            }
            XCTFail("Unexpected request: \(path)")
            throw APIError.invalidURL
        }

        let client = FairshareAPIClient(
            baseURL: baseURL,
            transport: transport,
            tokenStore: tokenStore,
            refreshCookieStore: cookieStore
        )
        let user = try await client.fetchCurrentUser()

        XCTAssertEqual(user, AuthUserResponse(username: "alex", name: "Alex"))
        XCTAssertEqual(tokenStore.loadToken(), "refreshed-jwt")
        XCTAssertEqual(cookieStore.loadCookie()?.value, "rotated-refresh-token")
        XCTAssertEqual(
            transport.recordedRequests.map { $0.url?.path },
            [
                "/api/auth/me",
                "/api/auth/refresh",
                "/api/auth/me",
            ])
    }

    func testUnauthorizedRefreshClearsAccessTokenAndRefreshCookie() async throws {
        let baseURL = try defaultBaseURL()
        let tokenStore = InMemoryTokenStore(token: "expired-jwt")
        let cookieStore = InMemoryRefreshCookieStore(
            cookie: StoredRefreshCookie(
                name: "fairshare_refresh",
                value: "revoked-refresh",
                host: "fairshare.example.com",
                isSecure: true,
                expiresAt: Date().addingTimeInterval(3600)
            )
        )
        let transport = MockHTTPTransport { request in
            let response = try makeTestResponse(for: request, statusCode: 401)
            return (Data(), response)
        }

        let client = FairshareAPIClient(
            baseURL: baseURL,
            transport: transport,
            tokenStore: tokenStore,
            refreshCookieStore: cookieStore
        )
        let refreshed = await client.refreshAccessToken()

        XCTAssertFalse(refreshed)
        XCTAssertNil(tokenStore.loadToken())
        XCTAssertNil(cookieStore.loadCookie())
    }

    func testLogoutSendsRefreshCookieAndClearsStoredCredentials() async throws {
        let baseURL = try defaultBaseURL()
        let tokenStore = InMemoryTokenStore(token: "active-jwt")
        let cookieStore = InMemoryRefreshCookieStore(
            cookie: StoredRefreshCookie(
                name: "fairshare_refresh",
                value: "session-refresh",
                host: "fairshare.example.com",
                isSecure: true,
                expiresAt: Date().addingTimeInterval(3600)
            )
        )
        let transport = MockHTTPTransport { request in
            XCTAssertEqual(request.url?.path, "/api/auth/logout")
            XCTAssertEqual(request.value(forHTTPHeaderField: "Cookie"), "fairshare_refresh=session-refresh")
            let response = try makeTestResponse(for: request, statusCode: 204)
            return (Data(), response)
        }

        let client = FairshareAPIClient(
            baseURL: baseURL,
            transport: transport,
            tokenStore: tokenStore,
            refreshCookieStore: cookieStore
        )
        await client.logout()

        XCTAssertNil(tokenStore.loadToken())
        XCTAssertNil(cookieStore.loadCookie())
        XCTAssertEqual(transport.clearedCookieURLs, [baseURL])
    }

    func testMigratesLegacyRefreshCookieIntoKeychainOnRefresh() async throws {
        let baseURL = try defaultBaseURL()
        let tokenStore = InMemoryTokenStore()
        let cookieStore = InMemoryRefreshCookieStore()
        let legacyCookie = StoredRefreshCookie(
            name: "fairshare_refresh",
            value: "legacy-cookie-value",
            host: "fairshare.example.com",
            isSecure: true,
            expiresAt: Date().addingTimeInterval(3600)
        )
        let transport = MockHTTPTransport(legacyCookie: legacyCookie) { request in
            XCTAssertEqual(request.value(forHTTPHeaderField: "Cookie"), "fairshare_refresh=legacy-cookie-value")
            let data = Data(#"{"token":"fresh-after-migration"}"#.utf8)
            let response = try makeTestResponse(
                for: request,
                statusCode: 200,
                headerFields: [
                    "Set-Cookie": "fairshare_refresh=new-keychain-value; Path=/; Max-Age=3600; HttpOnly; Secure"
                ]
            )
            return (data, response)
        }

        let client = FairshareAPIClient(
            baseURL: baseURL,
            transport: transport,
            tokenStore: tokenStore,
            refreshCookieStore: cookieStore
        )
        let refreshed = await client.refreshAccessToken()

        XCTAssertTrue(refreshed)
        XCTAssertEqual(tokenStore.loadToken(), "fresh-after-migration")
        XCTAssertEqual(cookieStore.loadCookie()?.value, "new-keychain-value")
    }

    func testSecureRefreshCookieIsNotSentOverHTTPOrDifferentHost() throws {
        let cookie = StoredRefreshCookie(
            name: "fairshare_refresh",
            value: "secret",
            host: "fairshare.example.com",
            isSecure: true,
            expiresAt: Date().addingTimeInterval(3600)
        )
        XCTAssertTrue(cookie.isValid(for: try makeTestURL("https://fairshare.example.com/api/auth/refresh")))
        XCTAssertFalse(cookie.isValid(for: try makeTestURL("http://fairshare.example.com/api/auth/refresh")))
        XCTAssertFalse(cookie.isValid(for: try makeTestURL("https://other.example.com/api/auth/refresh")))
    }

    func testSetBaseURLClearsAccessTokenAndRefreshCookie() async throws {
        let baseURL = try defaultBaseURL()
        let tokenStore = InMemoryTokenStore(token: "jwt")
        let cookieStore = InMemoryRefreshCookieStore(
            cookie: StoredRefreshCookie(
                name: "fairshare_refresh",
                value: "secret",
                host: "fairshare.example.com",
                isSecure: true,
                expiresAt: nil
            )
        )
        let transport = MockHTTPTransport { _ in
            XCTFail("No request expected")
            throw APIError.invalidURL
        }
        let client = FairshareAPIClient(
            baseURL: baseURL,
            transport: transport,
            tokenStore: tokenStore,
            refreshCookieStore: cookieStore
        )

        await client.setBaseURL(try makeTestURL("https://other.example.com"))

        XCTAssertNil(tokenStore.loadToken())
        XCTAssertNil(cookieStore.loadCookie())
        XCTAssertEqual(transport.clearedCookieURLs, [baseURL])
    }

    func testUnassignOnlyAfterExplicitConfirmation() async throws {
        let client = FairshareAPIClient(
            baseURL: try defaultBaseURL(),
            transport: MockHTTPTransport { request in
                XCTAssertEqual(request.httpMethod, "DELETE")
                if let query = request.url?.query {
                    XCTAssertEqual(query, "unassign=true")
                    return (Data(), try makeTestResponse(for: request, statusCode: 204))
                }
                let body = Data(#"{"code":"BUDGET_ITEM_ASSIGNED"}"#.utf8)
                return (body, try makeTestResponse(for: request, statusCode: 409))
            },
            tokenStore: InMemoryTokenStore(),
            refreshCookieStore: InMemoryRefreshCookieStore()
        )
        do {
            try await client.deleteBudgetItem(id: 7, unassign: false)
            XCTFail("Expected a confirmation request")
        } catch APIError.budgetItemAssigned {}
        try await client.deleteBudgetItem(id: 7, unassign: true)
    }

    func testExtractsBackendErrorMessageAndRequestID() async throws {
        let baseURL = try defaultBaseURL()
        let tokenStore = InMemoryTokenStore()
        let cookieStore = InMemoryRefreshCookieStore()
        let transport = MockHTTPTransport { request in
            let data = Data(#"{"message":"Invalid credentials"}"#.utf8)
            let response = try makeTestResponse(
                for: request,
                statusCode: 400,
                headerFields: ["X-Request-ID": "abc-123"]
            )
            return (data, response)
        }

        let client = FairshareAPIClient(
            baseURL: baseURL,
            transport: transport,
            tokenStore: tokenStore,
            refreshCookieStore: cookieStore
        )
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
        let subpathBase = try makeTestURL("https://example.com/fairshare")
        let tokenStore = InMemoryTokenStore(token: "jwt")
        let cookieStore = InMemoryRefreshCookieStore()
        let transport = MockHTTPTransport { request in
            XCTAssertEqual(request.url?.absoluteString, "https://example.com/fairshare/api/auth/me")
            let data = Data(#"{"username":"alex","name":"Alex"}"#.utf8)
            let response = try makeTestResponse(for: request, statusCode: 200)
            return (data, response)
        }

        let client = FairshareAPIClient(
            baseURL: subpathBase,
            transport: transport,
            tokenStore: tokenStore,
            refreshCookieStore: cookieStore
        )
        let user = try await client.fetchCurrentUser()
        XCTAssertEqual(user.username, "alex")
    }

    func testRedirectPolicyRejectsDowngradesAndCrossOriginRedirects() throws {
        let originHTTPS = try makeTestURL("https://fairshare.example.com/api/auth/me")
        let sameOriginPath = try makeTestURL("https://fairshare.example.com/fairshare/api/auth/me")
        let downgradedHTTP = try makeTestURL("http://fairshare.example.com/api/auth/me")
        let differentHost = try makeTestURL("https://evil.example.com/api/auth/me")
        let differentPort = try makeTestURL("https://fairshare.example.com:8443/api/auth/me")
        let withCredentials = try makeTestURL("https://user:pass@fairshare.example.com/api/auth/me")
        let originHTTP = try makeTestURL("http://fairshare.example.com/api/auth/me")
        let upgradedHTTPS = try makeTestURL("https://fairshare.example.com/api/auth/me")
        let upgradedOddPort = try makeTestURL("https://fairshare.example.com:9443/api/auth/me")

        XCTAssertTrue(URLSessionHTTPTransport.shouldAllowRedirect(from: originHTTPS, to: sameOriginPath))
        XCTAssertTrue(URLSessionHTTPTransport.shouldAllowRedirect(from: originHTTP, to: upgradedHTTPS))
        XCTAssertFalse(URLSessionHTTPTransport.shouldAllowRedirect(from: originHTTPS, to: downgradedHTTP))
        XCTAssertFalse(URLSessionHTTPTransport.shouldAllowRedirect(from: originHTTPS, to: differentHost))
        XCTAssertFalse(URLSessionHTTPTransport.shouldAllowRedirect(from: originHTTPS, to: differentPort))
        XCTAssertFalse(URLSessionHTTPTransport.shouldAllowRedirect(from: originHTTPS, to: withCredentials))
        XCTAssertFalse(URLSessionHTTPTransport.shouldAllowRedirect(from: originHTTP, to: upgradedOddPort))
    }

    func testLegacyHTTPCookieMigrationScrubsCookieStorage() throws {
        let baseURL = try defaultBaseURL()
        let storage = HTTPCookieStorage.sharedCookieStorage(
            forGroupContainerIdentifier: "test.fairshare.\(UUID().uuidString)"
        )
        let cookie = try XCTUnwrap(
            HTTPCookie(properties: [
                .domain: "fairshare.example.com",
                .path: "/",
                .name: "fairshare_refresh",
                .value: "legacy-token",
                .secure: "TRUE",
                .expires: Date().addingTimeInterval(3600),
            ])
        )
        storage.setCookie(cookie)

        let transport = URLSessionHTTPTransport(legacyCookieStorage: storage)
        let migrated = transport.migrateLegacyRefreshCookie(for: baseURL)

        XCTAssertEqual(migrated?.name, "fairshare_refresh")
        XCTAssertEqual(migrated?.value, "legacy-token")
        XCTAssertEqual(migrated?.isSecure, true)
        XCTAssertTrue((storage.cookies(for: baseURL) ?? []).isEmpty)
    }

    func testErrorExtractionIgnoresHTMLAndTruncatesLongMessages() async throws {
        let baseURL = try defaultBaseURL()
        let htmlTransport = MockHTTPTransport { request in
            let html = Data("<!DOCTYPE html><html><body><h1>502 Bad Gateway</h1></body></html>".utf8)
            let response = try makeTestResponse(for: request, statusCode: 502)
            return (html, response)
        }
        let htmlClient = FairshareAPIClient(
            baseURL: baseURL,
            transport: htmlTransport,
            tokenStore: InMemoryTokenStore(),
            refreshCookieStore: InMemoryRefreshCookieStore()
        )
        do {
            _ = try await htmlClient.fetchAuthStatus()
            XCTFail("Expected HTTP 502 error")
        } catch let APIError.httpError(statusCode, message, _, _, _) {
            XCTAssertEqual(statusCode, 502)
            XCTAssertNil(message)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }

        let longText = String(repeating: "A", count: 500)
        let longTransport = MockHTTPTransport { request in
            let response = try makeTestResponse(for: request, statusCode: 500)
            return (Data(longText.utf8), response)
        }
        let longClient = FairshareAPIClient(
            baseURL: baseURL,
            transport: longTransport,
            tokenStore: InMemoryTokenStore(),
            refreshCookieStore: InMemoryRefreshCookieStore()
        )
        do {
            _ = try await longClient.fetchAuthStatus()
            XCTFail("Expected HTTP 500 error")
        } catch let APIError.httpError(statusCode, message, _, _, _) {
            XCTAssertEqual(statusCode, 500)
            XCTAssertNotNil(message)
            XCTAssertLessThanOrEqual(message?.count ?? 0, 241)
            XCTAssertTrue(message?.hasSuffix("…") == true)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testImportPayloadValidatorEnforcesSizeLimitAndValidJSON() throws {
        let validJSON = Data(#"{"version":1}"#.utf8)
        XCTAssertEqual(try ImportPayloadValidator.validate(data: validJSON, maxBytes: 1024), validJSON)

        let invalidJSON = Data("not-json".utf8)
        XCTAssertThrowsError(try ImportPayloadValidator.validate(data: invalidJSON, maxBytes: 1024)) { error in
            XCTAssertEqual(error as? ImportPayloadValidator.ValidationError, .invalidJSON)
        }

        let oversized = Data(repeating: 0x20, count: 2048)
        XCTAssertThrowsError(try ImportPayloadValidator.validate(data: oversized, maxBytes: 1024)) { error in
            XCTAssertEqual(error as? ImportPayloadValidator.ValidationError, .fileTooLarge(maxMegabytes: 1))
        }
    }

    func testInMemoryETagCacheReusesBodyOn304AndInvalidatesOnMutation() async throws {
        let baseURL = try defaultBaseURL()
        let tokenStore = InMemoryTokenStore(token: "jwt")
        let cookieStore = InMemoryRefreshCookieStore()
        let transport = MockHTTPTransport { request in
            let path = request.url?.path ?? ""
            if request.httpMethod == "POST", path == "/api/categories" {
                let data = Data(#"{"id":2,"name":"Bonus","type":"INCOME","rank":2}"#.utf8)
                return (data, try makeTestResponse(for: request, statusCode: 200))
            }
            if request.value(forHTTPHeaderField: "If-None-Match") == "\"cat-v1\"" {
                return (Data(), try makeTestResponse(for: request, statusCode: 304))
            }
            let data = Data(#"[{"id":1,"name":"Wohnen","type":"EXPENSE","rank":1}]"#.utf8)
            let response = try makeTestResponse(
                for: request,
                statusCode: 200,
                headerFields: ["ETag": "\"cat-v1\""]
            )
            return (data, response)
        }

        let client = FairshareAPIClient(
            baseURL: baseURL,
            transport: transport,
            tokenStore: tokenStore,
            refreshCookieStore: cookieStore
        )

        let first = try await client.fetchCategories()
        XCTAssertEqual(first.map(\.name), ["Wohnen"])

        let second = try await client.fetchCategories()
        XCTAssertEqual(second.map(\.name), ["Wohnen"])
        XCTAssertEqual(transport.recordedRequests[1].value(forHTTPHeaderField: "If-None-Match"), "\"cat-v1\"")

        _ = try await client.createCategory(CreateCategoryRequest(name: "Bonus", type: .income))

        let afterMutation = try await client.fetchCategories()
        XCTAssertEqual(afterMutation.map(\.name), ["Wohnen"])
        XCTAssertNil(transport.recordedRequests[3].value(forHTTPHeaderField: "If-None-Match"))
        XCTAssertEqual(transport.recordedRequests.count, 4)
    }

    func testNegotiatesBankAccountsCapabilityAndRoutesAccountRequests() async throws {
        let baseURL = try defaultBaseURL()
        let tokenStore = InMemoryTokenStore(token: "jwt")
        let cookieStore = InMemoryRefreshCookieStore()
        let transport = MockHTTPTransport { request in
            let path = request.url?.path ?? ""
            if path == "/api/auth/me" {
                XCTAssertEqual(
                    request.value(forHTTPHeaderField: "Fairshare-Capabilities"),
                    "bank-accounts.v1"
                )
                let data = Data(#"{"username":"alex","name":"Alex"}"#.utf8)
                let response = try makeTestResponse(
                    for: request,
                    statusCode: 200,
                    headerFields: [
                        "Fairshare-Capabilities": "bank-accounts.v1",
                        "Link": "</api/bank-accounts>; rel=\"collection\"",
                    ]
                )
                return (data, response)
            }
            if request.httpMethod == "GET", path == "/api/bank-accounts" {
                XCTAssertEqual(
                    request.value(forHTTPHeaderField: "Fairshare-Capabilities"),
                    "bank-accounts.v1"
                )
                let data = Data(
                    #"[{"id":1,"name":"Gemeinsam","ownerId":null,"startDate":"2026-01-01","endDate":null,"iban":"DE89370400440532013000"}]"#
                        .utf8
                )
                return (data, try makeTestResponse(for: request, statusCode: 200))
            }
            if request.httpMethod == "POST", path == "/api/bank-accounts" {
                XCTAssertEqual(
                    request.value(forHTTPHeaderField: "Fairshare-Capabilities"),
                    "bank-accounts.v1"
                )
                let body = try XCTUnwrap(request.httpBody)
                let json = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
                XCTAssertEqual(json["iban"] as? String, "DE89370400440532013000")
                let data = Data(
                    #"{"id":2,"name":"Giro","ownerId":1,"startDate":"2026-01-01","endDate":null,"iban":"DE89370400440532013000"}"#
                        .utf8
                )
                return (data, try makeTestResponse(for: request, statusCode: 200))
            }
            if request.httpMethod == "POST", path == "/api/auth/logout" {
                return (Data(), try makeTestResponse(for: request, statusCode: 204))
            }
            XCTFail("Unexpected request: \(request.httpMethod ?? "?") \(path)")
            throw APIError.invalidURL
        }

        let client = FairshareAPIClient(
            baseURL: baseURL,
            transport: transport,
            tokenStore: tokenStore,
            refreshCookieStore: cookieStore
        )

        _ = try await client.fetchCurrentUser()
        let supported = await client.supportsBankAccounts()
        XCTAssertTrue(supported)

        let accounts = try await client.fetchBankAccounts()
        XCTAssertEqual(accounts.first?.iban, "DE89370400440532013000")

        let created = try await client.createBankAccount(
            CreateBankAccountRequest(
                name: "Giro",
                ownerId: 1,
                startDate: "2026-01-01",
                endDate: nil,
                iban: "DE89370400440532013000"
            )
        )
        XCTAssertEqual(created.id, 2)

        await client.logout()
        let supportedAfterLogout = await client.supportsBankAccounts()
        XCTAssertFalse(supportedAfterLogout)
    }

    func testNegotiatesBankAccountsCapabilityWithSubpathContextPathWithoutDoublingPrefix() async throws {
        let subpathBase = try makeTestURL("https://example.com/fairshare")
        let tokenStore = InMemoryTokenStore(token: "jwt")
        let cookieStore = InMemoryRefreshCookieStore()
        let transport = MockHTTPTransport { request in
            let path = request.url?.path ?? ""
            if path == "/fairshare/api/auth/me" {
                let data = Data(#"{"username":"alex","name":"Alex"}"#.utf8)
                let response = try makeTestResponse(
                    for: request,
                    statusCode: 200,
                    headerFields: [
                        "Fairshare-Capabilities": "bank-accounts.v1",
                        "Link": "</fairshare/api/bank-accounts>; rel=\"collection\"; title=\"bank-accounts.v1\"",
                    ]
                )
                return (data, response)
            }
            if request.httpMethod == "GET", path == "/fairshare/api/bank-accounts" {
                let data = Data(
                    #"[{"id":1,"name":"Gemeinsam","ownerId":null,"startDate":"2026-01-01","endDate":null,"iban":"DE89370400440532013000"}]"#
                        .utf8
                )
                return (data, try makeTestResponse(for: request, statusCode: 200))
            }
            XCTFail("Unexpected request: \(request.httpMethod ?? "?") \(path)")
            throw APIError.invalidURL
        }

        let client = FairshareAPIClient(
            baseURL: subpathBase,
            transport: transport,
            tokenStore: tokenStore,
            refreshCookieStore: cookieStore
        )

        _ = try await client.fetchCurrentUser()
        let supported = await client.supportsBankAccounts()
        XCTAssertTrue(supported)

        let accounts = try await client.fetchBankAccounts()
        XCTAssertEqual(accounts.first?.name, "Gemeinsam")
    }

    func testFallsBackToLegacySavingsAccountsWhenCapabilityNotAdvertised() async throws {
        let baseURL = try defaultBaseURL()
        let tokenStore = InMemoryTokenStore(token: "jwt")
        let cookieStore = InMemoryRefreshCookieStore()
        let transport = MockHTTPTransport { request in
            let path = request.url?.path ?? ""
            if path == "/api/auth/me" {
                let data = Data(#"{"username":"alex","name":"Alex"}"#.utf8)
                return (data, try makeTestResponse(for: request, statusCode: 200))
            }
            if request.httpMethod == "GET", path == "/api/savings-accounts" {
                XCTAssertNil(request.value(forHTTPHeaderField: "Fairshare-Capabilities"))
                let data = Data(
                    #"[{"id":1,"name":"Sparkonto","ownerId":null,"startDate":"2026-01-01","endDate":null}]"#
                        .utf8
                )
                return (data, try makeTestResponse(for: request, statusCode: 200))
            }
            if request.httpMethod == "POST", path == "/api/savings-accounts" {
                XCTAssertNil(request.value(forHTTPHeaderField: "Fairshare-Capabilities"))
                let body = try XCTUnwrap(request.httpBody)
                let json = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
                XCTAssertNil(json["iban"])
                let data = Data(
                    #"{"id":2,"name":"Tagesgeld","ownerId":1,"startDate":"2026-01-01","endDate":null}"#
                        .utf8
                )
                return (data, try makeTestResponse(for: request, statusCode: 200))
            }
            XCTFail("Unexpected request: \(request.httpMethod ?? "?") \(path)")
            throw APIError.invalidURL
        }

        let client = FairshareAPIClient(
            baseURL: baseURL,
            transport: transport,
            tokenStore: tokenStore,
            refreshCookieStore: cookieStore
        )

        _ = try await client.fetchCurrentUser()
        let supported = await client.supportsBankAccounts()
        XCTAssertFalse(supported)

        let accounts = try await client.fetchBankAccounts()
        XCTAssertEqual(accounts.first?.name, "Sparkonto")

        let created = try await client.createBankAccount(
            CreateBankAccountRequest(
                name: "Tagesgeld",
                ownerId: 1,
                startDate: "2026-01-01",
                endDate: nil,
                iban: "DE89370400440532013000"
            )
        )
        XCTAssertEqual(created.id, 2)
    }
}
