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

struct BankAccountResponse: Codable, Equatable, Identifiable, Sendable {
    let id: Int64?
    let name: String
    let ownerId: Int64?
    let startDate: String?
    let endDate: String?
    let iban: String?

    init(
        id: Int64?,
        name: String,
        ownerId: Int64?,
        startDate: String?,
        endDate: String?,
        iban: String? = nil
    ) {
        self.id = id
        self.name = name
        self.ownerId = ownerId
        self.startDate = startDate
        self.endDate = endDate
        self.iban = iban
    }

    var normalizedIBAN: String? {
        guard let iban else { return nil }
        let compact = iban.filter { !$0.isWhitespace }.uppercased()
        return compact.isEmpty ? nil : compact
    }

    var formattedIBAN: String? {
        guard let normalized = normalizedIBAN else { return nil }
        var groups: [String] = []
        var index = normalized.startIndex
        while index < normalized.endIndex {
            let end = normalized.index(index, offsetBy: 4, limitedBy: normalized.endIndex) ?? normalized.endIndex
            groups.append(String(normalized[index..<end]))
            index = end
        }
        return groups.joined(separator: " ")
    }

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

struct CreateBankAccountRequest: Codable, Equatable, Sendable {
    let name: String
    let ownerId: Int64?
    let startDate: String
    let endDate: String?
    let iban: String?

    init(
        name: String,
        ownerId: Int64?,
        startDate: String,
        endDate: String?,
        iban: String? = nil
    ) {
        self.name = name
        self.ownerId = ownerId
        self.startDate = startDate
        self.endDate = endDate
        self.iban = iban
    }
}

struct UpdateBankAccountRequest: Codable, Equatable, Sendable {
    let name: String
    let ownerId: Int64?
    let startDate: String
    let endDate: String?
    let iban: String?

    init(
        name: String,
        ownerId: Int64?,
        startDate: String,
        endDate: String?,
        iban: String? = nil
    ) {
        self.name = name
        self.ownerId = ownerId
        self.startDate = startDate
        self.endDate = endDate
        self.iban = iban
    }
}

enum ClassificationRuleMatchType: String, Codable, Equatable, Hashable, Sendable {
    case merchantAmount = "MERCHANT_AMOUNT"
    case counterpartyIban = "COUNTERPARTY_IBAN"
    case creditorId = "CREDITOR_ID"
    case merchant = "MERCHANT"
    case businessType = "BUSINESS_TYPE"
}

struct ClassificationRuleRequestDTO: Codable, Equatable, Sendable {
    let matchType: ClassificationRuleMatchType
    let matchValue: String
    let amount: Decimal?
    let currency: String?
    let categoryId: Int64?
    let budgetItemId: Int64?
    let ignored: Bool

    init(
        matchType: ClassificationRuleMatchType,
        matchValue: String,
        amount: Decimal? = nil,
        currency: String? = nil,
        categoryId: Int64? = nil,
        budgetItemId: Int64? = nil,
        ignored: Bool = false
    ) {
        self.matchType = matchType
        self.matchValue = matchValue
        self.amount = amount
        self.currency = currency
        self.categoryId = categoryId
        self.budgetItemId = budgetItemId
        self.ignored = ignored
    }
}

struct ClassificationRuleResponseDTO: Codable, Equatable, Identifiable, Sendable {
    let id: Int64
    let bankAccountId: Int64
    let matchType: ClassificationRuleMatchType
    let matchValue: String
    let amount: Decimal?
    let currency: String?
    let categoryId: Int64?
    let budgetItemId: Int64?
    let ignored: Bool
}
