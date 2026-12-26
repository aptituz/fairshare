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

struct IncomeItemSummary: Codable, Equatable, Sendable {
    let budgetItemId: Int64?
    let name: String
    let monthlyAmount: Decimal
    let frequency: BudgetFrequency
}

struct IncomePersonGroupResponse: Codable, Equatable, Sendable {
    let personId: Int64?
    let personName: String
    let total: Decimal
    let items: [IncomeItemSummary]
}

struct ExpenseItemSummary: Codable, Equatable, Sendable {
    let budgetItemId: Int64?
    let name: String
    let monthlyAmount: Decimal
    let frequency: BudgetFrequency
    let isDue: Bool

    private enum CodingKeys: String, CodingKey {
        case budgetItemId
        case name
        case monthlyAmount
        case frequency
        case isDue
        case due
    }

    init(
        budgetItemId: Int64?,
        name: String,
        monthlyAmount: Decimal,
        frequency: BudgetFrequency,
        isDue: Bool = false
    ) {
        self.budgetItemId = budgetItemId
        self.name = name
        self.monthlyAmount = monthlyAmount
        self.frequency = frequency
        self.isDue = isDue
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.budgetItemId = try container.decodeIfPresent(Int64.self, forKey: .budgetItemId)
        self.name = try container.decode(String.self, forKey: .name)
        self.monthlyAmount = try container.decode(Decimal.self, forKey: .monthlyAmount)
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
        try container.encode(name, forKey: .name)
        try container.encode(monthlyAmount, forKey: .monthlyAmount)
        try container.encode(frequency, forKey: .frequency)
        try container.encode(isDue, forKey: .isDue)
    }
}

struct ExpenseCategoryGroupResponse: Codable, Equatable, Sendable {
    let categoryId: Int64?
    let categoryName: String
    let rank: Int
    let total: Decimal
    let hasOneTimeOrDue: Bool
    let oneTimeDelta: Decimal
    let items: [ExpenseItemSummary]
}

struct ExpensePersonGroupResponse: Codable, Equatable, Sendable {
    let personId: Int64?
    let personName: String
    let total: Decimal
    let categories: [ExpenseCategoryGroupResponse]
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
    let totalHouseholdExpenditure: Decimal
    let householdBudgetBalance: Decimal
    let incomeGroups: [IncomePersonGroupResponse]
    let expenseGroups: [ExpensePersonGroupResponse]
}

struct MonthlyCostSplitResponse: Codable, Equatable, Sendable {
    let totalHouseholdIncome: Decimal
    let totalHouseholdIncomeRecurring: Decimal
    let totalHouseholdExpenditure: Decimal
    let sharedHouseholdExpenditureTotal: Decimal
    let sharedHouseholdDueExpensesTotal: Decimal
    let personalHouseholdDueExpensesTotal: Decimal
    let sharedHouseholdReserveShare: Decimal
    let sharedHouseholdBudgetBalanceWithoutOneTimeIncome: Decimal
    let budgetPerPerson: Decimal
    let costSplit: [PersonCostSplitResponse]
}
