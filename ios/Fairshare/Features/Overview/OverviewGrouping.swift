// Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
// SPDX-License-Identifier: GPL-3.0-only

import Foundation

enum OverviewAmountHighlight: Equatable, Sendable {
    case none
    case positive
    case negative

    static func forAmount(_ amount: Decimal) -> OverviewAmountHighlight {
        if amount < .zero {
            return .positive
        }
        if amount > .zero {
            return .negative
        }
        return .none
    }
}

struct OverviewIncomeRow: Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    let amount: Decimal
    let isOneTime: Bool
}

struct OverviewIncomePersonGroup: Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    let items: [OverviewIncomeRow]
    let total: Decimal?
}

struct OverviewExpenseRow: Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    let amount: Decimal
    let isOneTime: Bool
    let isDue: Bool
    let highlight: OverviewAmountHighlight
}

struct OverviewExpenseCategoryGroup: Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    let rank: Int
    let total: Decimal
    let highlight: OverviewAmountHighlight
    let items: [OverviewExpenseRow]
}

struct OverviewExpensePersonGroup: Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    let categories: [OverviewExpenseCategoryGroup]
    let total: Decimal
}

struct OverviewDueExpenseRow: Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    let personName: String
    let categoryName: String
    let frequency: BudgetFrequency
    let amount: Decimal
    let highlight: OverviewAmountHighlight

    var subtitle: String {
        var parts = [personName]
        if !categoryName.isEmpty {
            parts.append(categoryName)
        }
        if frequency != .unknown {
            parts.append(frequency.displayLabel)
        }
        return parts.joined(separator: " · ")
    }
}

struct OverviewDueExpensesSummary: Equatable, Sendable {
    let items: [OverviewDueExpenseRow]
    let total: Decimal
}

enum OverviewGrouping {
    private static let sharedGroupName = "Gemeinsam"

    static func incomeGroups(from summary: MonthlySummaryResponse) -> [OverviewIncomePersonGroup] {
        var groupedItems: [String: [BudgetItemSummary]] = [:]
        for item in summary.incomeByBudgetItem {
            let personName = item.personName.isEmpty ? sharedGroupName : item.personName
            groupedItems[personName, default: []].append(item)
        }

        let totalsByPerson: [String: Decimal] = Dictionary(
            summary.incomeByPerson.map { ($0.personName, $0.monthlyAmount) },
            uniquingKeysWith: { _, latest in latest }
        )

        let groups = groupedItems.map { name, items -> OverviewIncomePersonGroup in
            let sortedItems =
                items
                .sorted { $0.budgetItemName.localizedStandardCompare($1.budgetItemName) == .orderedAscending }
                .enumerated()
                .map { index, item in
                    OverviewIncomeRow(
                        id: "\(item.budgetItemId.map(String.init) ?? "item")-\(index)-\(item.budgetItemName)",
                        name: item.budgetItemName,
                        amount: item.monthlyAmount,
                        isOneTime: item.frequency == .oneTime
                    )
                }
            return OverviewIncomePersonGroup(
                id: name,
                name: name,
                items: sortedItems,
                total: totalsByPerson[name]
            )
        }

        return orderSharedFirst(groups, name: \.name)
    }

    static func expenseGroups(
        from summary: MonthlySummaryResponse,
        categoryRank: (_ categoryId: Int64?, _ fallbackName: String) -> Int
    ) -> [OverviewExpensePersonGroup] {
        struct CategoryAccumulator {
            let key: String
            let categoryId: Int64?
            let name: String
            var total: Decimal = .zero
            var hasOneTimeOrDue = false
            var oneTimeDelta: Decimal = .zero
            var items: [BudgetItemSummary] = []
        }

        var personBuckets: [String: [String: CategoryAccumulator]] = [:]

        for item in summary.expensesByBudgetItem {
            let personName = item.personName.isEmpty ? sharedGroupName : item.personName
            let categoryName = item.categoryName.isEmpty ? "Keine Kategorie" : item.categoryName
            let categoryKey: String
            if let categoryId = item.categoryId {
                categoryKey = "id-\(categoryId)"
            } else {
                categoryKey = "name-\(categoryName)"
            }

            var categoryMap = personBuckets[personName] ?? [:]
            var acc =
                categoryMap[categoryKey]
                ?? CategoryAccumulator(
                    key: categoryKey,
                    categoryId: item.categoryId,
                    name: categoryName
                )
            acc.total += item.monthlyAmount
            acc.items.append(item)
            if item.frequency == .oneTime || item.isDue {
                acc.hasOneTimeOrDue = true
                acc.oneTimeDelta += item.monthlyAmount
            }
            categoryMap[categoryKey] = acc
            personBuckets[personName] = categoryMap
        }

        let groups = personBuckets.map { personName, categoryMap -> OverviewExpensePersonGroup in
            let categories = categoryMap.values
                .map { acc -> OverviewExpenseCategoryGroup in
                    let rank = categoryRank(acc.categoryId, acc.name)
                    let sortedRows = acc.items
                        .sorted { $0.budgetItemName.localizedStandardCompare($1.budgetItemName) == .orderedAscending }
                        .enumerated()
                        .map { index, item in
                            let isSpecial = item.frequency == .oneTime || item.isDue
                            return OverviewExpenseRow(
                                id: "\(item.budgetItemId.map(String.init) ?? "item")-\(item.isDue)-\(index)-\(item.budgetItemName)",
                                name: item.budgetItemName,
                                amount: item.monthlyAmount,
                                isOneTime: item.frequency == .oneTime,
                                isDue: item.isDue,
                                highlight: isSpecial ? OverviewAmountHighlight.forAmount(item.monthlyAmount) : .none
                            )
                        }

                    let highlight: OverviewAmountHighlight =
                        acc.hasOneTimeOrDue
                        ? OverviewAmountHighlight.forAmount(acc.oneTimeDelta)
                        : .none

                    return OverviewExpenseCategoryGroup(
                        id: "\(personName)-\(acc.key)",
                        name: acc.name,
                        rank: rank,
                        total: acc.total,
                        highlight: highlight,
                        items: sortedRows
                    )
                }
                .sorted { lhs, rhs in
                    if lhs.rank != rhs.rank {
                        return lhs.rank < rhs.rank
                    }
                    return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
                }

            let groupTotal = categories.reduce(Decimal.zero) { $0 + $1.total }
            return OverviewExpensePersonGroup(
                id: personName,
                name: personName,
                categories: categories,
                total: groupTotal
            )
        }

        return orderSharedFirst(groups, name: \.name)
    }

    static func dueExpenses(from summary: MonthlySummaryResponse) -> OverviewDueExpensesSummary {
        struct NormalizedDueItem {
            let item: BudgetItemSummary
            let name: String
            let personName: String
            let categoryName: String
        }

        let normalizedItems = summary.expensesByBudgetItem
            .filter(\.isDue)
            .map { item -> NormalizedDueItem in
                let personName = item.personName.isEmpty ? sharedGroupName : item.personName
                let trimmedCategory = item.categoryName.trimmingCharacters(in: .whitespacesAndNewlines)
                let categoryName = trimmedCategory == "Uncategorized" ? "" : trimmedCategory
                let displayName = normalizedDueItemName(item.budgetItemName)
                return NormalizedDueItem(
                    item: item,
                    name: displayName,
                    personName: personName,
                    categoryName: categoryName
                )
            }
            .sorted { lhs, rhs in
                let lhsIsShared = lhs.personName == sharedGroupName
                let rhsIsShared = rhs.personName == sharedGroupName
                if lhsIsShared != rhsIsShared {
                    return lhsIsShared
                }
                let personOrder = lhs.personName.localizedStandardCompare(rhs.personName)
                if personOrder != .orderedSame {
                    return personOrder == .orderedAscending
                }
                return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
            }

        let rows = normalizedItems.enumerated().map { index, entry in
            OverviewDueExpenseRow(
                id: "\(entry.item.budgetItemId.map(String.init) ?? "item")-\(index)-\(entry.name)",
                name: entry.name,
                personName: entry.personName,
                categoryName: entry.categoryName,
                frequency: entry.item.frequency,
                amount: entry.item.monthlyAmount,
                highlight: OverviewAmountHighlight.forAmount(entry.item.monthlyAmount)
            )
        }

        let total = rows.reduce(Decimal.zero) { $0 + $1.amount }
        return OverviewDueExpensesSummary(items: rows, total: total)
    }

    private static func normalizedDueItemName(_ rawName: String) -> String {
        let trimmed = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        let suffixes = [" (faellig)", " (fällig)"]
        for suffix in suffixes where trimmed.lowercased().hasSuffix(suffix) {
            let stripped = String(trimmed.dropLast(suffix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
            if !stripped.isEmpty {
                return stripped
            }
        }
        return trimmed
    }

    private static func orderSharedFirst<T>(_ items: [T], name: KeyPath<T, String>) -> [T] {
        let sorted = items.sorted {
            $0[keyPath: name].localizedStandardCompare($1[keyPath: name]) == .orderedAscending
        }
        let shared = sorted.filter { $0[keyPath: name] == sharedGroupName }
        let others = sorted.filter { $0[keyPath: name] != sharedGroupName }
        return shared + others
    }
}
