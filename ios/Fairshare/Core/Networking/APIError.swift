// Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
// SPDX-License-Identifier: GPL-3.0-only

import Foundation

enum APIError: LocalizedError, Equatable, Sendable {
    case budgetItemAssigned
    case invalidURL
    case networkError(String)
    case decodingError(String)
    case httpError(statusCode: Int, message: String?, method: String, path: String, requestId: String?)

    var isUnauthorized: Bool {
        if case let .httpError(statusCode, _, _, _, _) = self {
            return statusCode == 401
        }
        return false
    }

    var errorDescription: String? {
        switch self {
        case .budgetItemAssigned:
            return "Diesem Budgetposten sind Umsätze oder Regeln zugeordnet."
        case .invalidURL:
            return "Ungültige Server-Adresse."
        case let .networkError(description):
            return "Verbindung zum Server fehlgeschlagen: \(description)"
        case let .decodingError(description):
            return "Antwort des Servers konnte nicht verarbeitet werden: \(description)"
        case let .httpError(statusCode, message, method, path, requestId):
            let baseMessage: String
            if let message, !message.isEmpty {
                baseMessage = message
            } else if statusCode == 401 {
                baseMessage = "Anmeldung erforderlich oder Sitzung abgelaufen."
            } else {
                baseMessage = "Anfrage fehlgeschlagen (HTTP \(statusCode))."
            }
            if let requestId, !requestId.isEmpty {
                return "\(baseMessage) (\(method) \(path); Request-ID: \(requestId))"
            }
            return "\(baseMessage) (\(method) \(path))"
        }
    }
}
