// Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
// SPDX-License-Identifier: GPL-3.0-only

import Foundation
import Observation

enum ServerConfigurationError: LocalizedError, Equatable {
    case invalidURL

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "Bitte gib eine gültige Server-URL mit http:// oder https:// ein."
        }
    }
}

@MainActor
@Observable
final class ServerConfigurationStore {
    static let defaultBaseURLString = "https://fairshare.schoenfeld.online/fairshare"
    private static let storageKey = "fairshare.serverBaseURL"

    private let userDefaults: UserDefaults

    private(set) var baseURL: URL

    init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
        let saved = userDefaults.string(forKey: Self.storageKey)
        if let saved, let normalized = Self.normalize(saved) {
            self.baseURL = normalized
        } else {
            self.baseURL = URL(string: Self.defaultBaseURLString)!
        }
    }

    var baseURLString: String {
        baseURL.absoluteString
    }

    @discardableResult
    func updateBaseURL(_ rawValue: String) throws -> URL {
        guard let normalized = Self.normalize(rawValue) else {
            throw ServerConfigurationError.invalidURL
        }
        baseURL = normalized
        userDefaults.set(normalized.absoluteString, forKey: Self.storageKey)
        return normalized
    }

    func resetToDefault() {
        baseURL = URL(string: Self.defaultBaseURLString)!
        userDefaults.removeObject(forKey: Self.storageKey)
    }

    static func normalize(_ rawValue: String) -> URL? {
        let trimmed = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              var components = URLComponents(string: trimmed),
              let scheme = components.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = components.host,
              !host.isEmpty
        else {
            return nil
        }
        components.scheme = scheme
        components.query = nil
        components.fragment = nil
        while components.path.hasSuffix("/") {
            components.path.removeLast()
        }
        return components.url
    }
}
