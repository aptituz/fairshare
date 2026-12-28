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

struct BankAccountBalanceResponse: Codable, Equatable, Identifiable, Sendable {
    let id: Int64?
    let bankAccountId: Int64
    let balanceDate: String
    let balanceAmount: Decimal

    enum CodingKeys: String, CodingKey {
        case id
        case bankAccountId = "savingsAccountId"
        case balanceDate
        case balanceAmount
    }

    var stableId: String {
        if let id {
            return "balance-\(id)"
        }
        return "synthetic-\(bankAccountId)-\(balanceDate)"
    }
}

struct BankAccountBalanceMonthResponse: Codable, Equatable, Identifiable, Sendable {
    let month: String
    let totalBalance: Decimal
    let expectedBalance: Decimal
    let expectedMonthlySavings: Decimal
    let actualMonthlySavings: Decimal?
    let balances: [BankAccountBalanceResponse]

    var id: String { month }

    var yearMonth: YearMonth? {
        YearMonth(apiString: month)
    }
}

struct CreateBankAccountBalanceRequest: Codable, Equatable, Sendable {
    let balanceDate: String
    let balanceAmount: Decimal
}

struct BankAccountBalanceInput: Codable, Equatable, Sendable {
    let bankAccountId: Int64
    let balanceAmount: Decimal

    enum CodingKeys: String, CodingKey {
        case bankAccountId = "savingsAccountId"
        case balanceAmount
    }
}

struct CreateBankAccountBalancesRequest: Codable, Equatable, Sendable {
    let balanceDate: String
    let balances: [BankAccountBalanceInput]
}
