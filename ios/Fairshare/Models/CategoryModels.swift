// Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
// SPDX-License-Identifier: GPL-3.0-only

import Foundation

enum BudgetItemType: String, Codable, Equatable, Sendable {
    case income = "INCOME"
    case expense = "EXPENSE"
    case unknown

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = BudgetItemType(rawValue: raw) ?? .unknown
    }
}

struct CategoryResponse: Codable, Equatable, Identifiable, Sendable {
    let id: Int64?
    let name: String
    let type: BudgetItemType
    let rank: Int
}
