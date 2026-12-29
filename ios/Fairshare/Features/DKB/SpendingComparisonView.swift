// Copyright (C) 2026 Fairshare contributors
// SPDX-License-Identifier: GPL-3.0-only

import SwiftUI

struct SpendingComparison {
    struct Row: Identifiable {
        let id: Int64?
        let name: String
        var planned: Decimal = 0
        var actual: Decimal = 0
    }

    var rows: [Int64?: Row] = [:]
    var openDebits: Decimal = 0
    var openCredits: Decimal = 0
    var unresolved = 0

    init(
        groups: [ExpensePersonGroupResponse], items: [CategorizedBooking],
        categories: [CategoryResponse], budgets: [BudgetItemResponse], owner: Int64? = nil
    ) {
        for group in groups where group.personId == owner {
            for category in group.categories {
                let key = category.categoryId
                for item in category.items where item.isDue || item.frequency == .monthly || item.frequency == .oneTime {
                    rows[key, default: Row(id: key, name: category.categoryName)].planned += item.monthlyAmount
                }
            }
        }
        addActuals(items, categories: categories, budgets: budgets)
    }

    private mutating func addActuals(
        _ items: [CategorizedBooking], categories: [CategoryResponse],
        budgets: [BudgetItemResponse]
    ) {
        for item in items {
            let amount = Decimal(item.booking.cents) / 100
            let key: Int64?
            let name: String
            switch item.resolution?.assignment {
            case .ignored: continue
            case let .category(id, fallback):
                key = id
                name = fallback
            case let .budgetItem(id, _, categoryId, categoryName):
                let budget = budgets.first { $0.stableCategorizationId == id || $0.id == id }
                if budget?.type == .income { continue }
                key = budget.map { $0.categoryId } ?? categoryId
                name = key == nil ? "Ohne Kategorie" : categoryName ?? "Unbekannte Kategorie"
            case nil:
                unresolved += 1
                if amount < 0 { openDebits -= amount } else { openCredits += amount }
                continue
            }
            let category = categories.first { $0.id == key }
            if category?.type == .income { continue }
            rows[key, default: Row(id: key, name: category?.name ?? name)].actual -= amount
        }
    }
}

struct SpendingComparisonView: View {
    let store: BudgetStore
    let owner: Int64?
    let budgets: [BudgetItemResponse]
    let month: YearMonth
    let items: [CategorizedBooking]
    @State private var summary: MonthlySummaryResponse?
    @State private var failure: String?
    @State private var retry = 0

    var body: some View {
        List {
            if let summary {
                let comparison = SpendingComparison(
                    groups: summary.expenseGroups, items: items,
                    categories: store.categories, budgets: budgets, owner: owner)
                let rows = comparison.rows.values.sorted { $0.name < $1.name }
                Section("\(store.personName(for: owner)) · \(month.displayTitle)") {
                    amounts("Gesamt", rows.reduce(0) { $0 + $1.planned }, rows.reduce(0) { $0 + $1.actual })
                    Text("Nur importierte Buchungen. Der Monat kann unvollständig sein. Gutschriften auf Ausgaben mindern das Ist.")
                        .font(.caption)
                    if comparison.unresolved > 0 {
                        Text("\(comparison.unresolved) offene Umsätze fehlen im Ist.")
                        LabeledContent("Belastungen", value: comparison.openDebits, format: .currency(code: "EUR"))
                        LabeledContent("Gutschriften", value: comparison.openCredits, format: .currency(code: "EUR"))
                    }
                }
                Section("Fällige Ausgaben nach Kategorie") {
                    ForEach(rows) { row in amounts(row.name, row.planned, row.actual) }
                }
            } else if let failure {
                Text(failure)
                Button("Erneut versuchen") { retry += 1 }
            } else {
                ProgressView()
            }
        }
        .navigationTitle("Soll / Ist")
        .task(id: retry) {
            failure = nil
            do { summary = try await store.fetchMonthlySummary(month: month) } catch { failure = error.localizedDescription }
        }
    }

    private func amounts(_ name: String, _ planned: Decimal, _ actual: Decimal) -> some View {
        VStack(alignment: .leading) {
            Text(name).bold()
            LabeledContent("Soll", value: planned, format: .currency(code: "EUR"))
            LabeledContent("Ist", value: actual, format: .currency(code: "EUR"))
            LabeledContent(
                actual > planned ? "Über Budget" : "Übrig",
                value: abs(planned - actual), format: .currency(code: "EUR"))
        }
    }
}
