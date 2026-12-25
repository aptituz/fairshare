// Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
// SPDX-License-Identifier: GPL-3.0-only

import Foundation

struct CreateCategoryRequest: Codable, Equatable, Sendable {
    let name: String
    let type: BudgetItemType
}

struct UpdateCategoryRequest: Codable, Equatable, Sendable {
    let name: String
}

struct SavingsAccountResponse: Codable, Equatable, Identifiable, Sendable {
    let id: Int64?
    let name: String
    let owner: PersonResponse?
    let startDate: String?
    let endDate: String?

    func isActive(on isoDate: String) -> Bool {
        if let startDate, !startDate.isEmpty, isoDate < String(startDate.prefix(10)) {
            return false
        }
        if let endDate, !endDate.isEmpty, isoDate > String(endDate.prefix(10)) {
            return false
        }
        return true
    }
}

struct CreateSavingsAccountRequest: Codable, Equatable, Sendable {
    let name: String
    let ownerId: Int64?
    let startDate: String
    let endDate: String?
}

struct UpdateSavingsAccountRequest: Codable, Equatable, Sendable {
    let name: String
    let ownerId: Int64?
    let startDate: String
    let endDate: String?
}
