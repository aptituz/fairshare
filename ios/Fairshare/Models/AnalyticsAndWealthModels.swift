// Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
// SPDX-License-Identifier: GPL-3.0-only

import Foundation

struct MonthlyTotalsResponse: Codable, Equatable, Identifiable, Sendable {
    let month: String
    let totalHouseholdIncome: Decimal
    let totalHouseholdExpenditure: Decimal
    let householdBudgetBalance: Decimal

    var id: String { month }

    var yearMonth: YearMonth? {
        YearMonth(apiString: month)
    }
}

struct YearlySummaryResponse: Codable, Equatable, Sendable {
    let year: Int
    let months: [MonthlyTotalsResponse]
}

struct MonthlyExpenseTotalResponse: Codable, Equatable, Identifiable, Sendable {
    let month: String
    let totalExpense: Decimal

    var id: String { month }

    var yearMonth: YearMonth? {
        YearMonth(apiString: month)
    }
}

struct YearlyExpenseSummaryResponse: Codable, Equatable, Sendable {
    let year: Int
    let months: [MonthlyExpenseTotalResponse]
}

struct SavingsAccountBalanceSummaryResponse: Codable, Equatable, Identifiable, Sendable {
    let month: String
    let totalBalance: Decimal
    let expectedBalance: Decimal
    let expectedMonthlySavings: Decimal

    var id: String { month }

    var yearMonth: YearMonth? {
        YearMonth(apiString: month)
    }
}

struct SavingsAccountBalanceResponse: Codable, Equatable, Identifiable, Sendable {
    let id: Int64?
    let savingsAccountId: Int64
    let balanceDate: String
    let balanceAmount: Decimal

    var stableId: String {
        if let id {
            return "balance-\(id)"
        }
        return "synthetic-\(savingsAccountId)-\(balanceDate)"
    }
}

struct SavingsAccountBalanceMonthResponse: Codable, Equatable, Identifiable, Sendable {
    let month: String
    let totalBalance: Decimal
    let expectedMonthlySavings: Decimal
    let actualMonthlySavings: Decimal?
    let balances: [SavingsAccountBalanceResponse]

    var id: String { month }

    var yearMonth: YearMonth? {
        YearMonth(apiString: month)
    }
}

struct CreateSavingsAccountBalanceRequest: Codable, Equatable, Sendable {
    let balanceDate: String
    let balanceAmount: Decimal
}

struct SavingsAccountBalanceInput: Codable, Equatable, Sendable {
    let savingsAccountId: Int64
    let balanceAmount: Decimal
}

struct CreateSavingsAccountBalancesRequest: Codable, Equatable, Sendable {
    let balanceDate: String
    let balances: [SavingsAccountBalanceInput]
}
