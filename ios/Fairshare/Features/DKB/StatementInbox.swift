// Copyright (C) 2026 Fairshare contributors
// SPDX-License-Identifier: GPL-3.0-only

import CryptoKit
import Foundation
import Security
import UserNotifications

enum StatementInbox {
    private static let notificationID = "fairshare.statement.review"

    static func setNotifications(_ enabled: Bool, scope: String) throws {
        let account = "notify." + scope
        if enabled {
            if try read(account) == nil { try add(Data([1]), account: account) }
        } else {
            try remove(account)
            clearNotification()
        }
    }

    static func notificationsEnabled(_ scope: String) -> Bool {
        (try? read("notify." + scope)) == Data([1])
    }

    static func clearNotification() {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [notificationID])
        center.removeDeliveredNotifications(withIdentifiers: [notificationID])
    }

    static func notifyIfEnabled(_ scope: String) async {
        guard notificationsEnabled(scope) else { return }
        let content = UNMutableNotificationContent()
        content.title = "Fairshare"
        content.body = "Zum Prüfen des Imports antippen."
        let request = UNNotificationRequest(identifier: notificationID, content: content, trigger: nil)
        try? await UNUserNotificationCenter.current().add(request)
    }

    enum Failure: String, LocalizedError {
        case signIn = "Bitte zuerst Fairshare öffnen und anmelden."
        case pending = "Bitte zuerst den geteilten Auszug in Fairshare unter Umsätze prüfen."
        case unavailable = "Die sichere Übergabe ist nicht verfügbar."
        var errorDescription: String? { rawValue }
    }

    static func scope(server: String, username: String) -> String {
        SHA256.hash(data: Data((server + "\n" + username).utf8)).map { String(format: "%02x", $0) }.joined()
    }

    private static func query(_ account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccessGroup as String: "DH7FZN68LB.online.schoenfeld.fairshare.statement-inbox",
            kSecAttrService as String: "statement-import.v1",
            kSecAttrAccount as String: account,
        ]
    }

    private static func read(_ account: String) throws -> Data? {
        var request = query(account)
        request[kSecReturnData as String] = true
        var item: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &item)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let value = item as? Data else { throw Failure.unavailable }
        return value
    }

    private static func add(_ data: Data, account: String) throws {
        var request = query(account)
        request[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        request[kSecValueData as String] = data
        let status = SecItemAdd(request as CFDictionary, nil)
        if status == errSecDuplicateItem { throw Failure.pending }
        guard status == errSecSuccess else { throw Failure.unavailable }
    }

    static func activate(_ scope: String?) throws {
        let data = scope.map { Data($0.utf8) }
        guard try read("active") != data else { return }
        try remove("active")
        if let data { try add(data, account: "active") }
    }

    static func activeScope() throws -> String {
        guard let data = try read("active"), let scope = String(data: data, encoding: .utf8) else {
            throw Failure.signIn
        }
        return scope
    }

    static func submit(_ statement: DKBStatement, scope: String) throws {
        guard try activeScope() == scope else { throw Failure.signIn }
        try add(JSONEncoder().encode(statement), account: scope)
    }

    static func pending(_ scope: String) throws -> DKBStatement? {
        guard let data = try read(scope) else { return nil }
        return try JSONDecoder().decode(DKBStatement.self, from: data)
    }

    static func remove(_ scope: String) throws {
        let status = SecItemDelete(query(scope) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw Failure.unavailable }
    }
}
