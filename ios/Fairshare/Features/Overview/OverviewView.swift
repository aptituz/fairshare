// Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
// SPDX-License-Identifier: GPL-3.0-only

import SwiftUI

struct OverviewView: View {
    @Bindable var store: BudgetStore
    let auth: AuthStore
    @Environment(\.scenePhase) private var scenePhase
    @State private var comparison: OverviewComparison?
    @State private var comparisonFailed = false
    @State private var refreshID = UUID()

    private var scope: String? {
        auth.currentUser.map { StatementInbox.scope(server: auth.serverConfig.baseURLString, username: $0.username) }
    }

    private struct Request: Equatable {
        let scope: String?
        let month: YearMonth
        let ready: Bool
        let refresh: UUID
    }

    private var request: Request {
        Request(
            scope: scope, month: store.selectedMonth,
            ready: scenePhase == .active && !store.isLoading && store.summary != nil, refresh: refreshID)
    }

    private func loadComparison(_ request: Request) async {
        comparison = nil
        comparisonFailed = false
        guard request.ready, let scope = request.scope, let summary = store.summary else { return }
        do {
            let library = StatementLibrary(root: URL.applicationSupportDirectory.appending(path: "DKB"), scope: scope)
            let ledgers = try await library.ledgers(months: [request.month.apiString])
            try Task.checkCancellation()
            guard !ledgers.isEmpty else { return }
            let budgets = try await store.overviewBudgetItems(for: request.month)
            let result = try await OverviewComparison.evaluate(
                ledgers, summary: summary,
                catalog: .init(
                    budgets: budgets, categories: store.categories,
                    persons: store.persons, accounts: store.bankAccounts))
            guard !Task.isCancelled, self.request == request else { return }
            comparison = result
        } catch {
            if !Task.isCancelled && self.request == request { comparisonFailed = true }
        }
    }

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
        .task(id: request) { await loadComparison(request) }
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
                if comparisonFailed {
                    Text("Buchungen konnten nicht verglichen werden.")
                } else if comparison?.hasUnresolvedBookings == true {
                    Text("Offene Buchungen: Haushaltssummen zeigen den Plan. Farbige Beträge basieren auf zugeordneten Buchungen.")
                } else if comparison?.hasBookings == true {
                    Text("Grün und Rot zeigen Ist-Beträge bei Abweichungen. Sonst gilt der Plan. * Einmalposten.")
                } else {
                    Text("Monatliche Auswertung der wiederkehrenden Posten. * markiert Einmalposten in diesem Monat.")
                }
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
            refreshID = UUID()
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
        let balance = comparison?.result(.balance, plan: summary.householdBudgetBalance)
        let negative =
            (balance?.provisional == false ? balance?.actual ?? summary.householdBudgetBalance : summary.householdBudgetBalance) < 0
        let balanceColor: Color = negative ? .red : .accentColor
        return Section("Monatsübersicht") {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Haushaltssaldo")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    ComparedAmount(plan: summary.householdBudgetBalance, result: balance)
                        .font(.title2.bold())
                        .monospacedDigit()
                        .foregroundStyle(balanceColor)
                }
                Spacer()
                Image(systemName: negative ? "arrow.down.right.circle.fill" : "checkmark.circle.fill")
                    .font(.title2)
                    .foregroundStyle(balanceColor)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 4)
            .accessibilityElement(children: .combine)

            HStack(spacing: 12) {
                MetricTile(
                    title: "Haushaltseinkommen",
                    value: summary.totalHouseholdIncome,
                    result: comparison?.result(.income, plan: summary.totalHouseholdIncome),
                    systemImage: "arrow.down.left",
                    tint: .accentColor
                )

                Divider()

                MetricTile(
                    title: "Haushaltsausgaben",
                    value: summary.totalHouseholdExpenditure,
                    result: comparison?.result(.expenses, plan: summary.totalHouseholdExpenditure, expense: true),
                    systemImage: "arrow.up.right",
                    tint: Color("BrandOrange")
                )
            }
            .padding(.vertical, 2)
        }
    }

    private func dueExpensesSection(summary: MonthlySummaryResponse) -> some View {
        let personId = store.persons.first { $0.username == auth.currentUser?.username }?.id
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
                            deviation: item.budgetItemId.flatMap { comparison?.result(.item($0), plan: item.amount, expense: true) }
                        )
                    }
                    AmountRow(
                        title: "\(group.name) Gesamt",
                        amount: group.total,
                        isEmphasized: true,
                        deviation: comparison?.dueResult(for: .init(groups: [group]))
                    )
                }

                if dueExpenses.groups.count > 1 {
                    AmountRow(
                        title: "Gesamt fällig",
                        amount: dueExpenses.total,
                        isEmphasized: true,
                        deviation: comparison?.dueResult(for: dueExpenses)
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
                            badgeText: item.isOneTime ? "*" : nil,
                            deviation: item.budgetItemId.flatMap { comparison?.result(.item($0), plan: item.amount) }
                        )
                    }

                    AmountRow(
                        title: "\(group.name) Gesamt",
                        amount: group.total,
                        isEmphasized: true, deviation: group.total.flatMap { comparison?.result(.incomeGroup(group.personId), plan: $0) }
                    )
                }
            }

            Section {
                AmountRow(
                    title: "Gesamthaushaltseinkommen",
                    amount: summary.totalHouseholdIncome,
                    isEmphasized: true,
                    useTintForAmount: true, deviation: comparison?.result(.income, plan: summary.totalHouseholdIncome)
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
                        ExpenseCategoryDisclosureRow(
                            category: category, owner: group.personId, month: store.selectedMonth, comparison: comparison)
                    }

                    AmountRow(
                        title: "\(group.name) Gesamt",
                        amount: group.total,
                        isEmphasized: true, deviation: comparison?.result(.expenseGroup(group.personId), plan: group.total, expense: true)
                    )
                }
            }

            Section {
                AmountRow(
                    title: "Gesamthaushaltsausgaben",
                    amount: summary.totalHouseholdExpenditure,
                    isEmphasized: true, deviation: comparison?.result(.expenses, plan: summary.totalHouseholdExpenditure, expense: true)
                )
            }
        }
    }
}

private struct MetricTile: View {
    let title: String
    let value: Decimal
    let result: OverviewComparison.Result?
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
            ComparedAmount(plan: value, result: result)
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
    let owner: Int64?
    let month: YearMonth
    let comparison: OverviewComparison?

    var body: some View {
        DisclosureGroup {
            ForEach(category.items) { item in
                let row = AmountRow(
                    title: item.name,
                    amount: item.amount,
                    isEmphasized: item.highlight != .none,
                    badgeText: item.isOneTime ? "*" : nil,
                    deviation: item.isDue || item.isOneTime || item.frequency == .monthly
                        ? item.budgetItemId.flatMap { comparison?.result(.item($0), plan: item.amount, expense: true) } : nil
                )
                if let id = item.budgetItemId,
                    item.isDue || !category.items.contains(where: { $0.isDue && $0.budgetItemId == id }),
                    let activity = comparison?.transactions(owner: owner, category: category.categoryId, itemID: id)
                {
                    NavigationLink {
                        CategoryTransactionsView(name: item.name, month: month, activity: activity)
                    } label: {
                        row
                    }
                } else {
                    row
                }
            }
            if let activity = comparison?.transactions(owner: owner, category: category.categoryId, itemID: nil) {
                NavigationLink {
                    CategoryTransactionsView(name: category.name, month: month, activity: activity)
                } label: {
                    AmountRow(title: "Ohne Unterkategorie", amount: activity.netExpense)
                }
            }
        } label: {
            AmountRow(
                title: category.name,
                amount: category.total,
                isEmphasized: category.highlight != .none,
                deviation: comparison?.result(.category(owner, category.categoryId), plan: category.total, expense: true)
            )
        }
    }
}

private struct CategoryTransactionsView: View {
    let name: String
    let month: YearMonth
    let activity: OverviewComparison.CategoryActivity

    var body: some View {
        List {
            Section {
                AmountRow(title: "Belastungen", amount: activity.debits)
                AmountRow(title: "Gutschriften", amount: activity.credits)
                AmountRow(title: "Nettoausgaben", amount: activity.netExpense, isEmphasized: true)
            } header: {
                Text(verbatim: month.displayTitle)
            } footer: {
                Text("Belastungen abzüglich Gutschriften. Geplante Rücklagen und Korrekturen sind keine Buchungen.")
            }
            Section("Buchungen") {
                let rows = activity.bookings.sorted { $0.booking.date > $1.booking.date }
                ForEach(rows.indices, id: \.self) { index in
                    BookingDisclosureRow(item: rows[index])
                }
            }
        }
        .navigationTitle(name)
        .navigationBarTitleDisplayMode(.inline)
    }
}
