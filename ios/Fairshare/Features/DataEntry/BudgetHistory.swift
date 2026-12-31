// Copyright (C) 2026 Fairshare contributors
// SPDX-License-Identifier: GPL-3.0-only

import Foundation

struct BudgetHistory {
    var averages: [Int64: Decimal] = [:]
    var transactions: [Int64: [String: [CategorizedBooking]]] = [:]

    struct Request: Equatable, Sendable {
        let scope: String?
        let month: YearMonth
        let owner: Int64?
        let type: BudgetItemType
        let budgets: [BudgetItemResponse]
        let categories: [CategoryResponse]
        let persons: [PersonResponse]
        let accounts: [BankAccountResponse]
        let refresh: UUID

        var months: Set<String> {
            Set((1...6).map { month.adding(months: -$0).apiString })
        }
    }

    static func load(_ request: Request) async throws -> BudgetHistory {
        guard let scope = request.scope, !request.budgets.isEmpty else { return BudgetHistory() }
        let library = StatementLibrary(root: URL.applicationSupportDirectory.appending(path: "DKB"), scope: scope)
        let ledgers = try await library.ledgers(months: request.months.union([request.month.apiString]))
        return try evaluate(for: request, ledgers: ledgers)
    }

    static func evaluate(for request: Request, ledgers: [DKBLedger]) throws -> BudgetHistory {
        let months = request.months
        let budgets = request.budgets.filter { $0.personId == request.owner && $0.type == request.type }
        var coverage = Set<String>()
        let window = months.union([request.month.apiString])
        var matched: [Int64: [CategorizedBooking]] = [:]
        for ledger in ledgers {
            try Task.checkCancellation()
            let profile = ledger.profile ?? CategorizationProfile()
            let destination = profile.destination ?? .shared
            guard destination.name(request.persons, request.accounts) != nil,
                destination.owner(request.accounts) == request.owner
            else { continue }
            let bookings = ledger.bookings.filter { window.contains(String($0.date.prefix(7))) }
            coverage.formUnion(bookings.map { String($0.date.prefix(7)) })
            let items = TransactionCategorizer.evaluate(
                bookings: bookings, profile: profile, categories: request.categories, budgets: budgets,
                persons: request.persons, accounts: request.accounts)
            for item in items {
                guard case .budgetItem(let id, _, _, _) = item.resolution?.assignment else { continue }
                matched[id, default: []].append(item)
            }
        }
        var history = BudgetHistory()
        for budget in budgets {
            guard let id = budget.id, let root = budget.stableCategorizationId else { continue }
            let rows = Set([id, root]).flatMap { matched[$0] ?? [] }.sorted { $0.booking.date > $1.booking.date }
            guard !rows.isEmpty else { continue }
            history.transactions[id] = Dictionary(grouping: rows) { String($0.booking.date.prefix(7)) }
            guard coverage.isSuperset(of: months), !budget.suspendedForMonth, !budget.categoryCorrection else { continue }
            let prior = rows.filter { months.contains(String($0.booking.date.prefix(7))) }
            guard !prior.isEmpty else { continue }
            let monthly = net(prior, type: request.type) / Decimal(months.count)
            let rounded = currencyValue(monthly)
            if rounded != currencyValue(budget.monthlyAmount) { history.averages[id] = rounded }
        }
        return history
    }

    static func net(_ rows: [CategorizedBooking], type: BudgetItemType) -> Decimal {
        let amount = rows.reduce(Decimal.zero) { $0 + Decimal($1.booking.cents) } / 100
        return type == .expense ? -amount : amount
    }

    private static func currencyValue(_ amount: Decimal) -> Decimal {
        var value = amount
        var rounded = Decimal.zero
        NSDecimalRound(&rounded, &value, 2, .plain)
        return rounded
    }
}
