// Copyright (C) 2026 Fairshare contributors
// SPDX-License-Identifier: GPL-3.0-only

import Foundation

struct OverviewComparison: Sendable {
    enum Key: Hashable {
        case income, expenses, balance
        case item(Int64)
        case incomeGroup(Int64?)
        case expenseGroup(Int64?)
        case category(Int64?, Int64?)
    }

    struct Result: Sendable {
        let actual: Decimal
        let delta: Decimal
        let provisional: Bool

        var hasDeviation: Bool { !provisional && delta != 0 }
    }

    struct CategoryActivity: Sendable {
        var bookings: [CategorizedBooking] = []
        var debits: Decimal = 0
        var credits: Decimal = 0
        var netExpense: Decimal { debits - credits }

        mutating func record(_ item: CategorizedBooking, amount: Decimal) {
            bookings.append(item)
            if amount < 0 { debits -= amount } else { credits += amount }
        }
    }

    private var activity: [Key: [Int64?: CategoryActivity]] = [:]

    func transactions(owner: Int64?, category: Int64?, itemID: Int64?) -> CategoryActivity? {
        activity[.category(owner, category)]?[itemID]
    }

    private var amounts: [Key: Decimal] = [:]
    private var incomplete: Set<Key> = []
    private(set) var hasUnresolvedBookings = false
    private var categoryOnly: Set<Key> = []
    private var reserves: [Key: Decimal] = [:]

    var hasBookings: Bool { !amounts.isEmpty || hasUnresolvedBookings }

    init(summary: MonthlySummaryResponse) {
        for group in summary.expenseGroups {
            for category in group.categories {
                for item in category.items {
                    if !item.isDue && item.frequency != .monthly && item.frequency != .oneTime {
                        for key in [Key.expenses, .expenseGroup(group.personId), .category(group.personId, category.categoryId)] {
                            reserves[key, default: 0] += item.monthlyAmount
                        }
                    }
                }
            }
        }
    }

    private mutating func markHouseholdIncomplete() {
        hasUnresolvedBookings = true
        incomplete.formUnion([.income, .expenses, .balance])
    }

    private mutating func markUnresolved(owner: Int64?) {
        // An unassigned booking can change totals, but has no known item or category.
        markHouseholdIncomplete()
        incomplete.formUnion([.incomeGroup(owner), .expenseGroup(owner)])
    }

    mutating func add(_ items: [CategorizedBooking], owner: Int64?, budgets: [BudgetItemResponse], categories: [CategoryResponse]) {
        for item in items {
            let amount = Decimal(item.booking.cents) / 100
            let type: BudgetItemType
            let category: Int64?
            let itemID: Int64?
            switch item.resolution?.assignment {
            case .ignored: continue
            case .category(let id, _):
                itemID = nil
                category = id
                type = categories.first { $0.id == id }?.type ?? .unknown
                categoryOnly.insert(type == .income ? .incomeGroup(owner) : .category(owner, id))
            case .budgetItem(let id, _, _, _):
                guard let budget = budgets.first(where: { $0.stableCategorizationId == id || $0.id == id }),
                    let currentID = budget.id, budget.personId == owner, budget.type != .unknown
                else {
                    markUnresolved(owner: owner)
                    continue
                }
                itemID = currentID
                type = budget.type
                category = budget.categoryId
                amounts[.item(currentID), default: 0] += type == .income ? amount : -amount
            case nil:
                markUnresolved(owner: owner)
                continue
            }
            switch type {
            case .income:
                amounts[.income, default: 0] += amount
                amounts[.incomeGroup(owner), default: 0] += amount
            case .expense:
                amounts[.expenses, default: 0] -= amount
                amounts[.expenseGroup(owner), default: 0] -= amount
                let key = Key.category(owner, category)
                activity[key, default: [:]][itemID, default: CategoryActivity()].record(item, amount: amount)
                amounts[key, default: 0] -= amount
            case .unknown: markUnresolved(owner: owner)
            }
        }
    }

    mutating func checkCoverage(_ summary: MonthlySummaryResponse) {
        for group in summary.incomeGroups {
            let key = Key.incomeGroup(group.personId)
            let missing = group.items.contains { item in
                item.monthlyAmount != 0 && item.budgetItemId.flatMap { amounts[.item($0)] } == nil
            }
            if (group.total != 0 && amounts[key] == nil) || (missing && !categoryOnly.contains(key)) {
                incomplete.formUnion([.income, key])
            }
        }
        checkExpenseCoverage(summary)
        if summary.totalHouseholdIncome != 0 && amounts[.income] == nil { incomplete.insert(.income) }
        if summary.totalHouseholdExpenditure != reserves[.expenses, default: 0] && amounts[.expenses] == nil {
            incomplete.insert(.expenses)
        }
        if !incomplete.isDisjoint(with: [.income, .expenses]) { incomplete.insert(.balance) }
        if amounts[.income] != nil || amounts[.expenses] != nil {
            amounts[.balance] = amounts[.income, default: 0] - amounts[.expenses, default: 0] - reserves[.expenses, default: 0]
        }
    }

    private mutating func checkExpenseCoverage(_ summary: MonthlySummaryResponse) {
        for group in summary.expenseGroups {
            for category in group.categories {
                let key = Key.category(group.personId, category.categoryId)
                let missing = category.items.contains { item in
                    (item.isDue || item.frequency == .monthly || item.frequency == .oneTime)
                        && item.monthlyAmount != 0 && item.budgetItemId.flatMap { amounts[.item($0)] } == nil
                }
                if (category.total != reserves[key, default: 0] && amounts[key] == nil) || (missing && !categoryOnly.contains(key)) {
                    incomplete.formUnion([.expenses, .expenseGroup(group.personId), key])
                }
            }
        }
    }

    func dueResult(for summary: OverviewDueExpensesSummary) -> Result? {
        let ids = Set(summary.items.map(\.budgetItemId))
        let values = ids.compactMap { id in id.flatMap { amounts[.item($0)] } }
        guard !values.isEmpty else { return nil }
        let actual = values.reduce(Decimal.zero, +)
        return Result(actual: actual, delta: summary.total - actual, provisional: values.count != ids.count)
    }

    func result(_ key: Key, plan: Decimal, expense: Bool = false) -> Result? {
        guard let actual = amounts[key] else { return nil }
        // Keep planned reserve contributions unchanged. Only cash payments vary with bookings.
        let adjusted = actual + reserves[key, default: 0]
        return Result(
            actual: adjusted, delta: expense ? plan - adjusted : adjusted - plan, provisional: incomplete.contains(key))
    }
}

extension OverviewComparison {
    struct Catalog: Sendable {
        let budgets: [BudgetItemResponse]
        let categories: [CategoryResponse]
        let persons: [PersonResponse]
        let accounts: [BankAccountResponse]
    }

    static func evaluate(
        _ ledgers: [DKBLedger], summary: MonthlySummaryResponse, catalog: Catalog
    ) async throws -> OverviewComparison {
        let categories = catalog.categories
        let persons = catalog.persons
        let accounts = catalog.accounts
        var comparison = OverviewComparison(summary: summary)
        for ledger in ledgers {
            try Task.checkCancellation()
            let profile = ledger.profile ?? CategorizationProfile()
            let destination = profile.destination ?? .shared
            guard destination.name(persons, accounts) != nil else {
                comparison.markHouseholdIncomplete()
                continue
            }
            let owner = destination.owner(accounts)
            let scoped = catalog.budgets.filter { $0.personId == owner }
            let items = TransactionCategorizer.evaluate(
                bookings: ledger.bookings, profile: profile, categories: categories, budgets: scoped, persons: persons, accounts: accounts)
            comparison.add(items, owner: owner, budgets: scoped, categories: categories)
        }
        comparison.checkCoverage(summary)
        return comparison
    }
}
