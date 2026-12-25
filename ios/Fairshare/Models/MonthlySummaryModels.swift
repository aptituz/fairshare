// Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
// SPDX-License-Identifier: GPL-3.0-only

import Foundation

enum BudgetFrequency: String, Codable, Equatable, Sendable {
    case monthly = "MONTHLY"
    case oneTime = "ONE_TIME"
    case quarterly = "QUARTERLY"
    case halfYearly = "HALF_YEARLY"
    case yearly = "YEARLY"
    case unknown

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = BudgetFrequency(rawValue: raw) ?? .unknown
    }
}

struct CategoryExpenseSummary: Codable, Equatable, Sendable {
    let categoryId: Int64?
    let categoryName: String
    let monthlyAmount: Decimal
}

struct PersonAmountSummary: Codable, Equatable, Sendable {
    let personId: Int64?
    let personName: String
    let monthlyAmount: Decimal
}

struct BudgetItemSummary: Codable, Equatable, Sendable {
    let budgetItemId: Int64?
    let budgetItemName: String
    let monthlyAmount: Decimal
    let personId: Int64?
    let personName: String
    let categoryId: Int64?
    let categoryName: String
    let frequency: BudgetFrequency
    let isDue: Bool

    private enum CodingKeys: String, CodingKey {
        case budgetItemId
        case budgetItemName
        case monthlyAmount
        case personId
        case personName
        case categoryId
        case categoryName
        case frequency
        case isDue
        case due
    }

    init(
        budgetItemId: Int64?,
        budgetItemName: String,
        monthlyAmount: Decimal,
        personId: Int64?,
        personName: String,
        categoryId: Int64?,
        categoryName: String,
        frequency: BudgetFrequency,
        isDue: Bool = false
    ) {
        self.budgetItemId = budgetItemId
        self.budgetItemName = budgetItemName
        self.monthlyAmount = monthlyAmount
        self.personId = personId
        self.personName = personName
        self.categoryId = categoryId
        self.categoryName = categoryName
        self.frequency = frequency
        self.isDue = isDue
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.budgetItemId = try container.decodeIfPresent(Int64.self, forKey: .budgetItemId)
        self.budgetItemName = try container.decode(String.self, forKey: .budgetItemName)
        self.monthlyAmount = try container.decode(Decimal.self, forKey: .monthlyAmount)
        self.personId = try container.decodeIfPresent(Int64.self, forKey: .personId)
        self.personName = try container.decode(String.self, forKey: .personName)
        self.categoryId = try container.decodeIfPresent(Int64.self, forKey: .categoryId)
        self.categoryName = try container.decode(String.self, forKey: .categoryName)
        self.frequency = try container.decode(BudgetFrequency.self, forKey: .frequency)
        if let value = try container.decodeIfPresent(Bool.self, forKey: .isDue) {
            self.isDue = value
        } else if let value = try container.decodeIfPresent(Bool.self, forKey: .due) {
            self.isDue = value
        } else {
            self.isDue = false
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(budgetItemId, forKey: .budgetItemId)
        try container.encode(budgetItemName, forKey: .budgetItemName)
        try container.encode(monthlyAmount, forKey: .monthlyAmount)
        try container.encodeIfPresent(personId, forKey: .personId)
        try container.encode(personName, forKey: .personName)
        try container.encodeIfPresent(categoryId, forKey: .categoryId)
        try container.encode(categoryName, forKey: .categoryName)
        try container.encode(frequency, forKey: .frequency)
        try container.encode(isDue, forKey: .isDue)
    }
}

struct PersonCostSplitResponse: Codable, Equatable, Identifiable, Sendable {
    let personId: Int64?
    let name: String
    let personalIncome: Decimal
    let personalExpenses: Decimal
    let personalReserveShare: Decimal
    let personalUsableIncome: Decimal
    let personalCostShare: Decimal
    let personalContribution: Decimal

    var id: String {
        if let personId {
            return "person-\(personId)"
        }
        return "name-\(name)"
    }
}

struct MonthlySummaryResponse: Codable, Equatable, Sendable {
    let totalHouseholdIncome: Decimal
    let totalHouseholdIncomeRecurring: Decimal
    let totalHouseholdExpenditure: Decimal
    let totalHouseholdDueExpenses: Decimal
    let householdBudgetBalance: Decimal
    let sharedHouseholdBudgetBalanceWithoutOneTimeIncome: Decimal
    let expensesByCategory: [CategoryExpenseSummary]
    let incomeByCategory: [CategoryExpenseSummary]
    let incomeByBudgetItem: [BudgetItemSummary]
    let incomeByPerson: [PersonAmountSummary]
    let expensesByPerson: [PersonAmountSummary]
    let expensesByBudgetItem: [BudgetItemSummary]
    let sharedHouseholdIncomeTotal: Decimal
    let sharedHouseholdExpenditureTotal: Decimal
    let sharedHouseholdDueExpensesTotal: Decimal
    let personalHouseholdDueExpensesTotal: Decimal
    let sharedHouseholdReserveShare: Decimal
    let budgetPerPerson: Decimal
    let costSplit: [PersonCostSplitResponse]
}
