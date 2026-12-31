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
    let budgetItemId: Int64?
    let id: String
    let name: String
    let amount: Decimal
    let isOneTime: Bool
}

struct OverviewIncomePersonGroup: Identifiable, Equatable, Sendable {
    let personId: Int64?
    let id: String
    let name: String
    let items: [OverviewIncomeRow]
    let total: Decimal?
}

struct OverviewExpenseRow: Identifiable, Equatable, Sendable {
    let budgetItemId: Int64?
    let id: String
    let name: String
    let amount: Decimal
    let isOneTime: Bool
    let frequency: BudgetFrequency
    let isDue: Bool
    let highlight: OverviewAmountHighlight
}

struct OverviewExpenseCategoryGroup: Identifiable, Equatable, Sendable {
    let categoryId: Int64?
    let id: String
    let name: String
    let rank: Int
    let total: Decimal
    let highlight: OverviewAmountHighlight
    let items: [OverviewExpenseRow]
}

struct OverviewExpensePersonGroup: Identifiable, Equatable, Sendable {
    let personId: Int64?
    let id: String
    let name: String
    let categories: [OverviewExpenseCategoryGroup]
    let total: Decimal
}

struct OverviewDueExpenseRow: Identifiable, Equatable, Sendable {
    let budgetItemId: Int64?
    let id: String
    let name: String
    let categoryName: String
    let frequency: BudgetFrequency
    let amount: Decimal
    let highlight: OverviewAmountHighlight

    var subtitle: String {
        var parts: [String] = []
        if !categoryName.isEmpty {
            parts.append(categoryName)
        }
        if frequency != .unknown {
            parts.append(frequency.displayLabel)
        }
        return parts.joined(separator: " · ")
    }
}

struct OverviewDuePersonGroup: Identifiable, Equatable, Sendable {
    let id: Int64?
    let name: String
    let items: [OverviewDueExpenseRow]
    var total: Decimal { items.reduce(0) { $0 + $1.amount } }
}

struct OverviewDueExpensesSummary: Equatable, Sendable {
    let groups: [OverviewDuePersonGroup]
    var items: [OverviewDueExpenseRow] { groups.flatMap(\.items) }
    var total: Decimal { groups.reduce(0) { $0 + $1.total } }
}

enum OverviewGrouping {
    private static let sharedGroupName = "Gemeinsam"

    static func incomeGroups(from summary: MonthlySummaryResponse) -> [OverviewIncomePersonGroup] {
        summary.incomeGroups.map { group in
            let rows = group.items.enumerated().map { index, item in
                OverviewIncomeRow(
                    budgetItemId: item.budgetItemId,
                    id: "\(item.budgetItemId.map(String.init) ?? "item")-\(index)-\(item.name)",
                    name: item.name,
                    amount: item.monthlyAmount,
                    isOneTime: item.frequency == .oneTime
                )
            }
            return OverviewIncomePersonGroup(
                personId: group.personId,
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
                        budgetItemId: item.budgetItemId,
                        id: "\(item.budgetItemId.map(String.init) ?? "item")-\(item.isDue)-\(index)-\(item.name)",
                        name: item.name,
                        amount: item.monthlyAmount,
                        isOneTime: item.frequency == .oneTime,
                        frequency: item.frequency,
                        isDue: item.isDue,
                        highlight: isSpecial ? OverviewAmountHighlight.forAmount(item.monthlyAmount) : .none
                    )
                }
                let highlight: OverviewAmountHighlight =
                    category.hasOneTimeOrDue
                    ? OverviewAmountHighlight.forAmount(category.oneTimeDelta)
                    : .none

                return OverviewExpenseCategoryGroup(
                    categoryId: category.categoryId,
                    id: "\(group.personName)-\(categoryKey)",
                    name: category.categoryName,
                    rank: category.rank,
                    total: category.total,
                    highlight: highlight,
                    items: rows
                )
            }

            return OverviewExpensePersonGroup(
                personId: group.personId,
                id: group.personName,
                name: group.personName,
                categories: categories,
                total: group.total
            )
        }
    }

    static func dueExpenses(from summary: MonthlySummaryResponse, personId: Int64?) -> OverviewDueExpensesSummary {
        let visible = summary.expenseGroups.filter { $0.personId == nil || $0.personId == personId }
        let groups = Dictionary(grouping: visible, by: \.personId)
        let owners: [Int64?] = [nil] + (personId.map { [$0] } ?? [])
        return OverviewDueExpensesSummary(
            groups: owners.compactMap { owner in
                guard let entries = groups[owner] else { return nil }
                var rows: [OverviewDueExpenseRow] = []
                for category in entries.flatMap(\.categories) {
                    let categoryName = category.categoryName.trimmingCharacters(in: .whitespacesAndNewlines)
                    for item in category.items where item.isDue {
                        let name = normalizedDueItemName(item.name)
                        rows.append(
                            OverviewDueExpenseRow(
                                budgetItemId: item.budgetItemId,
                                id: "\(item.budgetItemId.map(String.init) ?? "item")-\(rows.count)-\(name)",
                                name: name,
                                categoryName: categoryName == "Uncategorized" ? "" : categoryName,
                                frequency: item.frequency,
                                amount: item.monthlyAmount,
                                highlight: OverviewAmountHighlight.forAmount(item.monthlyAmount)
                            ))
                    }
                }
                guard !rows.isEmpty else { return nil }
                rows.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
                let name = owner == nil ? sharedGroupName : entries.first?.personName ?? ""
                return OverviewDuePersonGroup(id: owner, name: name.isEmpty ? "Ich" : name, items: rows)
            })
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
