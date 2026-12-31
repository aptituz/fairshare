// Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
// SPDX-License-Identifier: GPL-3.0-only

import SwiftUI

struct OverviewView: View {
    @Bindable var store: BudgetStore
    let username: String?
    let onOpenAccount: () -> Void

    @State private var filter: SectionFilter = .all

    private enum SectionFilter: String, CaseIterable, Identifiable {
        case all = "Alle"
        case income = "Einnahmen"
        case expenses = "Ausgaben"

        var id: String { rawValue }
    }

    var body: some View {
        Group {
            if store.isLoading && store.summary == nil {
                loadingView
            } else if let errorMessage = store.errorMessage, store.summary == nil {
                errorUnavailableView(message: errorMessage)
            } else {
                contentList
            }
        }
        .navigationTitle("Übersicht")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(action: onOpenAccount) {
                    Image(systemName: "person.crop.circle")
                }
                .accessibilityLabel("Konto")
            }
        }
        .task(id: store.selectedMonth) {
            if store.summary == nil {
                await store.loadSummary()
            }
        }
    }

    private var loadingView: some View {
        VStack(spacing: 16) {
            monthBar
                .padding(.horizontal)
                .padding(.top, 8)
            Spacer()
            ProgressView("Übersicht wird geladen…")
                .foregroundStyle(.secondary)
            Spacer()
        }
        .background(Color(.systemGroupedBackground))
    }

    private func errorUnavailableView(message: String) -> some View {
        VStack(spacing: 0) {
            monthBar
                .padding(.horizontal)
                .padding(.top, 8)

            ContentUnavailableView {
                Label("Daten nicht verfügbar", systemImage: "wifi.exclamationmark")
            } description: {
                Text(message)
            } actions: {
                Button("Erneut laden") {
                    Task { await store.loadSummary() }
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .background(Color(.systemGroupedBackground))
    }

    private var monthBar: some View {
        MonthYearBar(
            selectedMonth: store.selectedMonth,
            onShift: { delta in
                Task { await store.shiftMonth(by: delta) }
            },
            onSelect: { month in
                Task { await store.selectMonth(month) }
            }
        )
    }

    private var contentList: some View {
        List {
            Section {
                monthBar
                    .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
                    .listRowBackground(Color.clear)
            } footer: {
                Text("Monatliche Auswertung der wiederkehrenden Posten. * markiert Einmalposten in diesem Monat.")
            }

            if let errorMessage = store.errorMessage {
                Section {
                    Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                }
            }

            if let summary = store.summary {
                totalsSection(summary: summary)
                dueExpensesSection(summary: summary)

                Section {
                    Picker("Bereich", selection: $filter) {
                        ForEach(SectionFilter.allCases) { option in
                            Text(option.rawValue).tag(option)
                        }
                    }
                    .pickerStyle(.segmented)
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                    .listRowBackground(Color.clear)
                }

                if filter == .all || filter == .income {
                    incomeSections(summary: summary)
                }

                if filter == .all || filter == .expenses {
                    expenseSections(summary: summary)
                }
            }
        }
        .listStyle(.insetGrouped)
        .refreshable {
            await store.loadSummary()
        }
        .overlay(alignment: .top) {
            if store.isLoading && store.summary != nil {
                ProgressView()
                    .padding(8)
                    .background(.regularMaterial, in: Circle())
                    .padding(.top, 8)
            }
        }
    }

    private func totalsSection(summary: MonthlySummaryResponse) -> some View {
        let balanceColor: Color = summary.householdBudgetBalance < .zero ? .red : .accentColor
        return Section("Monatsübersicht") {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Haushaltssaldo")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text(FairshareCurrencyFormatter.format(summary.householdBudgetBalance))
                        .font(.title2.bold())
                        .monospacedDigit()
                        .foregroundStyle(balanceColor)
                }
                Spacer()
                Image(systemName: summary.householdBudgetBalance < .zero ? "arrow.down.right.circle.fill" : "checkmark.circle.fill")
                    .font(.title2)
                    .foregroundStyle(balanceColor)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 4)
            .accessibilityElement(children: .combine)

            HStack(spacing: 12) {
                MetricTile(
                    title: "Haushaltseinkommen",
                    value: FairshareCurrencyFormatter.format(summary.totalHouseholdIncome),
                    systemImage: "arrow.down.left",
                    tint: .accentColor
                )

                Divider()

                MetricTile(
                    title: "Haushaltsausgaben",
                    value: FairshareCurrencyFormatter.format(summary.totalHouseholdExpenditure),
                    systemImage: "arrow.up.right",
                    tint: Color("BrandOrange")
                )
            }
            .padding(.vertical, 2)
        }
    }

    private func dueExpensesSection(summary: MonthlySummaryResponse) -> some View {
        let personId = store.persons.first { $0.username == username }?.id
        let dueExpenses = OverviewGrouping.dueExpenses(from: summary, personId: personId)

        return Section {
            if dueExpenses.items.isEmpty {
                Label("Keine fälligen Ausgaben in diesem Monat.", systemImage: "calendar.badge.checkmark")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(dueExpenses.groups) { group in
                    Text(group.name).font(.headline)
                    ForEach(group.items) { item in
                        AmountRow(
                            title: item.name,
                            subtitle: item.subtitle.isEmpty ? nil : item.subtitle,
                            amount: item.amount,
                            amountColor: overviewHighlightColor(item.highlight)
                        )
                    }
                    AmountRow(
                        title: "\(group.name) Gesamt",
                        amount: group.total,
                        isEmphasized: true,
                        amountColor: overviewHighlightColor(OverviewAmountHighlight.forAmount(group.total))
                    )
                }

                if dueExpenses.groups.count > 1 {
                    AmountRow(
                        title: "Gesamt fällig",
                        amount: dueExpenses.total,
                        isEmphasized: true,
                        amountColor: overviewHighlightColor(OverviewAmountHighlight.forAmount(dueExpenses.total))
                    )
                }
            }
        } header: {
            HStack {
                Text("Fällige Ausgaben")
                Spacer()
                if !dueExpenses.items.isEmpty {
                    Text("\(dueExpenses.items.count)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
        }
    }

    @ViewBuilder
    private func incomeSections(summary: MonthlySummaryResponse) -> some View {
        let groups = OverviewGrouping.incomeGroups(from: summary)

        if groups.isEmpty {
            Section("Einnahmen") {
                Label("Füge Einnahmen hinzu, um diese Liste zu füllen.", systemImage: "plus.circle")
                    .foregroundStyle(.secondary)
            }
        } else {
            ForEach(groups) { group in
                Section("Einnahmen · \(group.name)") {
                    ForEach(group.items) { item in
                        AmountRow(
                            title: item.name,
                            amount: item.amount,
                            isEmphasized: item.isOneTime,
                            titleColor: item.isOneTime ? .blue : nil,
                            amountColor: item.isOneTime ? .blue : nil,
                            badgeText: item.isOneTime ? "*" : nil
                        )
                    }

                    AmountRow(
                        title: "\(group.name) Gesamt",
                        amount: group.total,
                        isEmphasized: true
                    )
                }
            }

            Section {
                AmountRow(
                    title: "Gesamthaushaltseinkommen",
                    amount: summary.totalHouseholdIncome,
                    isEmphasized: true,
                    useTintForAmount: true
                )
            }
        }
    }

    @ViewBuilder
    private func expenseSections(summary: MonthlySummaryResponse) -> some View {
        let groups = OverviewGrouping.expenseGroups(from: summary)

        if groups.isEmpty {
            Section("Ausgaben") {
                Label("Füge Ausgaben hinzu, um diese Liste zu füllen.", systemImage: "plus.circle")
                    .foregroundStyle(.secondary)
            }
        } else {
            ForEach(groups) { group in
                Section("Ausgaben · \(group.name)") {
                    ForEach(group.categories) { category in
                        ExpenseCategoryDisclosureRow(category: category)
                    }

                    AmountRow(
                        title: "\(group.name) Gesamt",
                        amount: group.total,
                        isEmphasized: true
                    )
                }
            }

            Section {
                AmountRow(
                    title: "Gesamthaushaltsausgaben",
                    amount: summary.totalHouseholdExpenditure,
                    isEmphasized: true
                )
            }
        }
    }
}

private struct MetricTile: View {
    let title: String
    let value: String
    let systemImage: String
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Image(systemName: systemImage)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(tint)
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Text(value)
                .font(.headline)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

private struct ExpenseCategoryDisclosureRow: View {
    let category: OverviewExpenseCategoryGroup

    var body: some View {
        DisclosureGroup {
            ForEach(category.items) { item in
                AmountRow(
                    title: item.name,
                    amount: item.amount,
                    isEmphasized: item.highlight != .none,
                    titleColor: overviewHighlightColor(item.highlight),
                    amountColor: overviewHighlightColor(item.highlight),
                    badgeText: item.isOneTime ? "*" : nil
                )
            }
        } label: {
            AmountRow(
                title: category.name,
                amount: category.total,
                isEmphasized: category.highlight != .none,
                titleColor: overviewHighlightColor(category.highlight),
                amountColor: overviewHighlightColor(category.highlight)
            )
        }
    }
}

private func overviewHighlightColor(_ highlight: OverviewAmountHighlight) -> Color? {
    switch highlight {
    case .none:
        return nil
    case .positive:
        return .green
    case .negative:
        return .red
    }
}
