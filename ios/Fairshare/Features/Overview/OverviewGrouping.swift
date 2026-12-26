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
        summary.incomeGroups.map { group in
            let rows = group.items.enumerated().map { index, item in
                OverviewIncomeRow(
                    id: "\(item.budgetItemId.map(String.init) ?? "item")-\(index)-\(item.name)",
                    name: item.name,
                    amount: item.monthlyAmount,
                    isOneTime: item.frequency == .oneTime
                )
            }
            return OverviewIncomePersonGroup(
                id: group.personName,
                name: group.personName,
                items: rows,
                total: group.total
            )
        }
    }

    static func expenseGroups(from summary: MonthlySummaryResponse) -> [OverviewExpensePersonGroup] {
        summary.expenseGroups.map { group in
            let categories = group.categories.map { category -> OverviewExpenseCategoryGroup in
                let categoryKey = category.categoryId.map { "id-\($0)" } ?? "name-\(category.categoryName)"
                let rows = category.items.enumerated().map { index, item in
                    let isSpecial = item.frequency == .oneTime || item.isDue
                    return OverviewExpenseRow(
                        id: "\(item.budgetItemId.map(String.init) ?? "item")-\(item.isDue)-\(index)-\(item.name)",
                        name: item.name,
                        amount: item.monthlyAmount,
                        isOneTime: item.frequency == .oneTime,
                        isDue: item.isDue,
                        highlight: isSpecial ? OverviewAmountHighlight.forAmount(item.monthlyAmount) : .none
                    )
                }
                let highlight: OverviewAmountHighlight =
                    category.hasOneTimeOrDue
                    ? OverviewAmountHighlight.forAmount(category.oneTimeDelta)
                    : .none

                return OverviewExpenseCategoryGroup(
                    id: "\(group.personName)-\(categoryKey)",
                    name: category.categoryName,
                    rank: category.rank,
                    total: category.total,
                    highlight: highlight,
                    items: rows
                )
            }

            return OverviewExpensePersonGroup(
                id: group.personName,
                name: group.personName,
                categories: categories,
                total: group.total
            )
        }
    }

    private struct NormalizedDueItem {
        let item: ExpenseItemSummary
        let name: String
        let personName: String
        let categoryName: String
    }

    static func dueExpenses(from summary: MonthlySummaryResponse) -> OverviewDueExpensesSummary {
        var normalizedItems: [NormalizedDueItem] = []

        for group in summary.expenseGroups {
            let personName = group.personName.isEmpty ? sharedGroupName : group.personName
            for category in group.categories {
                let trimmedCategory = category.categoryName.trimmingCharacters(in: .whitespacesAndNewlines)
                let categoryName = trimmedCategory == "Uncategorized" ? "" : trimmedCategory
                for item in category.items where item.isDue {
                    normalizedItems.append(
                        NormalizedDueItem(
                            item: item,
                            name: normalizedDueItemName(item.name),
                            personName: personName,
                            categoryName: categoryName
                        )
                    )
                }
            }
        }

        let sortedItems = normalizedItems.sorted { lhs, rhs in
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

        let rows = sortedItems.enumerated().map { index, entry in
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
}
