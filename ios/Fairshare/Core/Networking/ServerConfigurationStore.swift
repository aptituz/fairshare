// Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
// SPDX-License-Identifier: GPL-3.0-only

import Foundation
import Observation

enum ServerConfigurationError: LocalizedError, Equatable {
    case invalidURL
    case credentialsNotAllowed
    case insecureSchemeNotAllowed

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "Bitte gib eine gültige Server-URL ein."
        case .credentialsNotAllowed:
            return "Die Server-URL darf keinen Benutzernamen und kein Passwort enthalten."
        case .insecureSchemeNotAllowed:
            #if DEBUG
            return "Unsicheres http:// ist nur für lokale Entwicklungsserver erlaubt. Bitte verwende https://."
            #else
            return "Bitte verwende eine sichere https://-Verbindung."
            #endif
        }
    }
}

@MainActor
@Observable
final class ServerConfigurationStore {
    static let defaultBaseURLString = "https://fairshare.schoenfeld.online/fairshare"
    private static let storageKey = "fairshare.serverBaseURL"
    private static let defaultBaseURL: URL = {
        guard let url = URL(string: defaultBaseURLString) else {
            preconditionFailure("Invalid defaultBaseURLString: \(defaultBaseURLString)")
        }
        return url
    }()

    #if DEBUG
    static let defaultAllowInsecureLocalHTTP = true
    #else
    static let defaultAllowInsecureLocalHTTP = false
    #endif

    private let userDefaults: UserDefaults
    private let allowInsecureLocalHTTP: Bool

    private(set) var baseURL: URL

    init(
        userDefaults: UserDefaults = .standard,
        allowInsecureLocalHTTP: Bool = ServerConfigurationStore.defaultAllowInsecureLocalHTTP
    ) {
        self.userDefaults = userDefaults
        self.allowInsecureLocalHTTP = allowInsecureLocalHTTP
        let saved = userDefaults.string(forKey: Self.storageKey)
        if let saved,
            let normalized = Self.normalize(saved, allowInsecureLocalHTTP: allowInsecureLocalHTTP)
        {
            self.baseURL = normalized
        } else {
            self.baseURL = Self.defaultBaseURL
        }
    }

    var baseURLString: String {
        baseURL.absoluteString
    }

    @discardableResult
    func updateBaseURL(_ rawValue: String) throws -> URL {
        let normalized = try Self.validateAndNormalize(
            rawValue,
            allowInsecureLocalHTTP: allowInsecureLocalHTTP
        )
        baseURL = normalized
        userDefaults.set(normalized.absoluteString, forKey: Self.storageKey)
        return normalized
    }

    func resetToDefault() {
        baseURL = Self.defaultBaseURL
        userDefaults.removeObject(forKey: Self.storageKey)
    }

    static func normalize(
        _ rawValue: String,
        allowInsecureLocalHTTP: Bool = ServerConfigurationStore.defaultAllowInsecureLocalHTTP
    ) -> URL? {
        try? validateAndNormalize(rawValue, allowInsecureLocalHTTP: allowInsecureLocalHTTP)
    }

    static func validateAndNormalize(
        _ rawValue: String,
        allowInsecureLocalHTTP: Bool = ServerConfigurationStore.defaultAllowInsecureLocalHTTP
    ) throws -> URL {
        let trimmed = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
            var components = URLComponents(string: trimmed),
            let scheme = components.scheme?.lowercased(),
            scheme == "http" || scheme == "https",
            let host = components.host,
            !host.isEmpty
        else {
            throw ServerConfigurationError.invalidURL
        }

        if components.user != nil || components.password != nil {
            throw ServerConfigurationError.credentialsNotAllowed
        }

        if scheme == "http" {
            guard allowInsecureLocalHTTP, isLocalHost(host) else {
                throw ServerConfigurationError.insecureSchemeNotAllowed
            }
        }

        components.scheme = scheme
        components.query = nil
        components.fragment = nil
        while components.path.hasSuffix("/") {
            components.path.removeLast()
        }
        guard let url = components.url else {
            throw ServerConfigurationError.invalidURL
        }
        return url
    }

    static func isLocalHost(_ rawHost: String) -> Bool {
        let trimmed = rawHost.trimmingCharacters(in: CharacterSet(charactersIn: "[]")).lowercased()
        if trimmed == "localhost" || trimmed == "127.0.0.1" || trimmed == "::1" {
            return true
        }
        if trimmed.hasSuffix(".local") && trimmed.count > ".local".count {
            return true
        }
        let octets = trimmed.split(separator: ".").compactMap { Int($0) }
        guard octets.count == 4, octets.allSatisfy({ (0...255).contains($0) }) else {
            return false
        }
        // RFC 1918 private LAN ranges and loopback 127.0.0.0/8.
        if octets[0] == 10 || octets[0] == 127 {
            return true
        }
        if octets[0] == 192 && octets[1] == 168 {
            return true
        }
        if octets[0] == 172 && (16...31).contains(octets[1]) {
            return true
        }
        return false
    }
}
