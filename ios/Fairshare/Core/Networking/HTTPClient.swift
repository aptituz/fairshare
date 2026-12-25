// Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
// SPDX-License-Identifier: GPL-3.0-only

import Foundation

protocol HTTPTransport: Sendable {
    func data(for request: URLRequest) async throws -> (Data, HTTPURLResponse)
    func clearCookies(for baseURL: URL)
}

final class URLSessionHTTPTransport: HTTPTransport, @unchecked Sendable {
    private let session: URLSession
    private let cookieStorage: HTTPCookieStorage

    init(
        configuration: URLSessionConfiguration = .default,
        cookieStorage: HTTPCookieStorage = .shared
    ) {
        let config = configuration
        config.httpCookieStorage = cookieStorage
        config.httpShouldSetCookies = true
        config.httpCookieAcceptPolicy = .always
        config.timeoutIntervalForRequest = 30
        self.cookieStorage = cookieStorage
        self.session = URLSession(configuration: config)
    }

    func data(for request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw APIError.networkError("Ungültige HTTP-Antwort")
        }
        return (data, httpResponse)
    }

    func clearCookies(for baseURL: URL) {
        guard let cookies = cookieStorage.cookies(for: baseURL) else {
            return
        }
        for cookie in cookies {
            cookieStorage.deleteCookie(cookie)
        }
    }
}
