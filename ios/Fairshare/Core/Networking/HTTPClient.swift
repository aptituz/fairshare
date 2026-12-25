// Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
// SPDX-License-Identifier: GPL-3.0-only

import Foundation

protocol HTTPTransport: Sendable {
    func data(for request: URLRequest) async throws -> (Data, HTTPURLResponse)
    func clearCookies(for baseURL: URL)
    func migrateLegacyRefreshCookie(for baseURL: URL) -> StoredRefreshCookie?
}

extension HTTPTransport {
    func migrateLegacyRefreshCookie(for baseURL: URL) -> StoredRefreshCookie? {
        nil
    }
}

private final class RedirectPolicyDelegate: NSObject, URLSessionTaskDelegate, Sendable {
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        let sourceURL = task.currentRequest?.url ?? task.originalRequest?.url
        if URLSessionHTTPTransport.shouldAllowRedirect(from: sourceURL, to: request.url) {
            completionHandler(request)
        } else {
            completionHandler(nil)
        }
    }
}

final class URLSessionHTTPTransport: HTTPTransport, @unchecked Sendable {
    private static let defaultRefreshCookieName = "fairshare_refresh"

    private let session: URLSession
    private let legacyCookieStorage: HTTPCookieStorage

    init(
        configuration: URLSessionConfiguration = .ephemeral,
        legacyCookieStorage: HTTPCookieStorage = .shared
    ) {
        let config = configuration
        // Financial API responses and refresh tokens must never be cached to disk or stored in shared cookie jars.
        config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.httpShouldSetCookies = false
        config.httpCookieStorage = nil
        config.httpCookieAcceptPolicy = .never
        config.urlCredentialStorage = nil
        config.timeoutIntervalForRequest = 30
        self.legacyCookieStorage = legacyCookieStorage
        self.session = URLSession(
            configuration: config,
            delegate: RedirectPolicyDelegate(),
            delegateQueue: nil
        )
    }

    deinit {
        session.finishTasksAndInvalidate()
    }

    func data(for request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw APIError.networkError("Ungültige HTTP-Antwort")
        }
        return (data, httpResponse)
    }

    func clearCookies(for baseURL: URL) {
        guard let cookies = legacyCookieStorage.cookies(for: baseURL) else {
            return
        }
        for cookie in cookies {
            legacyCookieStorage.deleteCookie(cookie)
        }
    }

    func migrateLegacyRefreshCookie(for baseURL: URL) -> StoredRefreshCookie? {
        guard let cookies = legacyCookieStorage.cookies(for: baseURL), !cookies.isEmpty else {
            return nil
        }

        let now = Date()
        let selected = cookies.first(where: { $0.name == Self.defaultRefreshCookieName }) ?? cookies.first

        // Scrub all legacy on-disk cookies for this server so refresh tokens only live in Keychain.
        for cookie in cookies {
            legacyCookieStorage.deleteCookie(cookie)
        }

        guard let cookie = selected,
            !cookie.value.isEmpty,
            let host = baseURL.host?.lowercased()
        else {
            return nil
        }
        if let expiresDate = cookie.expiresDate, expiresDate <= now {
            return nil
        }

        return StoredRefreshCookie(
            name: cookie.name,
            value: cookie.value,
            host: host,
            isSecure: cookie.isSecure,
            expiresAt: cookie.expiresDate
        )
    }

    static func shouldAllowRedirect(from originalURL: URL?, to targetURL: URL?) -> Bool {
        guard let originalURL,
            let targetURL,
            let originalScheme = originalURL.scheme?.lowercased(),
            let targetScheme = targetURL.scheme?.lowercased(),
            targetScheme == "http" || targetScheme == "https",
            let originalHost = originalURL.host?.lowercased(),
            let targetHost = targetURL.host?.lowercased(),
            !originalHost.isEmpty,
            originalHost == targetHost,
            targetURL.user == nil,
            targetURL.password == nil
        else {
            return false
        }

        // Never allow downgrading HTTPS to cleartext HTTP.
        if originalScheme == "https" && targetScheme != "https" {
            return false
        }

        let originalPort = effectivePort(for: originalURL, scheme: originalScheme)
        let targetPort = effectivePort(for: targetURL, scheme: targetScheme)

        if originalScheme == targetScheme {
            return originalPort == targetPort
        }

        // Allow same-host http -> https upgrade only to standard HTTPS port (443).
        return targetScheme == "https" && targetPort == 443
    }

    private static func effectivePort(for url: URL, scheme: String) -> Int {
        if let port = url.port {
            return port
        }
        return scheme == "https" ? 443 : 80
    }
}
