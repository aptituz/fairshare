// Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
// SPDX-License-Identifier: GPL-3.0-only

import Foundation
import OSLog
import Security

protocol TokenStoring: Sendable {
    func loadToken() -> String?
    func saveToken(_ token: String)
    func clearToken()
}

struct StoredRefreshCookie: Codable, Equatable, Sendable {
    let name: String
    let value: String
    let host: String
    let isSecure: Bool
    let expiresAt: Date?

    func isValid(for url: URL, now: Date = Date()) -> Bool {
        guard !name.isEmpty,
            !value.isEmpty,
            let requestHost = url.host?.lowercased(),
            requestHost == host.lowercased()
        else {
            return false
        }
        if isSecure, url.scheme?.lowercased() != "https" {
            return false
        }
        if let expiresAt, expiresAt <= now {
            return false
        }
        return true
    }

    var headerValue: String {
        "\(name)=\(value)"
    }
}

protocol RefreshCookieStoring: Sendable {
    func loadCookie() -> StoredRefreshCookie?
    func saveCookie(_ cookie: StoredRefreshCookie)
    func clearCookie()
}

final class KeychainTokenStore: TokenStoring, Sendable {
    private static let logger = Logger(subsystem: "online.schoenfeld.fairshare", category: "keychain")

    private let service: String
    private let account: String

    init(
        service: String = "online.schoenfeld.fairshare.auth",
        account: String = "fairshare.jwt"
    ) {
        self.service = service
        self.account = account
    }

    func loadToken() -> String? {
        guard let data = KeychainHelper.load(service: service, account: account, logger: Self.logger),
            let token = String(data: data, encoding: .utf8),
            !token.isEmpty
        else {
            return nil
        }
        return token
    }

    func saveToken(_ token: String) {
        guard let data = token.data(using: .utf8) else {
            return
        }
        KeychainHelper.save(data: data, service: service, account: account, logger: Self.logger)
    }

    func clearToken() {
        KeychainHelper.delete(service: service, account: account, logger: Self.logger)
    }
}

final class KeychainRefreshCookieStore: RefreshCookieStoring, Sendable {
    private static let logger = Logger(subsystem: "online.schoenfeld.fairshare", category: "keychain")

    private let service: String
    private let account: String

    init(
        service: String = "online.schoenfeld.fairshare.auth",
        account: String = "fairshare.refreshCookie"
    ) {
        self.service = service
        self.account = account
    }

    func loadCookie() -> StoredRefreshCookie? {
        guard let data = KeychainHelper.load(service: service, account: account, logger: Self.logger) else {
            return nil
        }
        return try? JSONDecoder().decode(StoredRefreshCookie.self, from: data)
    }

    func saveCookie(_ cookie: StoredRefreshCookie) {
        guard let data = try? JSONEncoder().encode(cookie) else {
            return
        }
        KeychainHelper.save(data: data, service: service, account: account, logger: Self.logger)
    }

    func clearCookie() {
        KeychainHelper.delete(service: service, account: account, logger: Self.logger)
    }
}

private enum KeychainHelper {
    static func load(service: String, account: String, logger: Logger) -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound {
            return nil
        }
        guard status == errSecSuccess, let data = result as? Data else {
            logger.error("Keychain read failed account=\(account, privacy: .public) status=\(status)")
            return nil
        }
        return data
    }

    static func save(data: Data, service: String, account: String, logger: Logger) {
        let baseQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
        ]
        let updateStatus = SecItemUpdate(baseQuery as CFDictionary, attributes as CFDictionary)
        if updateStatus == errSecSuccess {
            return
        }
        if updateStatus != errSecItemNotFound {
            // Re-create the item cleanly if an attribute/accessibility migration prevents in-place update.
            SecItemDelete(baseQuery as CFDictionary)
        }
        var addQuery = baseQuery
        addQuery[kSecValueData as String] = data
        addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
        if addStatus != errSecSuccess {
            logger.error("Keychain write failed account=\(account, privacy: .public) status=\(addStatus)")
        }
    }

    static func delete(service: String, account: String, logger: Logger) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        let status = SecItemDelete(query as CFDictionary)
        if status != errSecSuccess && status != errSecItemNotFound {
            logger.error("Keychain delete failed account=\(account, privacy: .public) status=\(status)")
        }
    }
}
