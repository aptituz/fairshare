// Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
// SPDX-License-Identifier: GPL-3.0-only

import Charts
import SwiftUI

struct YearlyOverviewView: View {
    @Bindable var store: BudgetStore
    let onOpenAccount: () -> Void

    @State private var yearlySummary: YearlySummaryResponse?
    @State private var isLoading = false
    @State private var errorMessage: String?

    var body: some View {
        Group {
            if isLoading && yearlySummary == nil {
                loadingView
            } else if let errorMessage, yearlySummary == nil {
                errorView(message: errorMessage)
            } else {
                contentList
            }
        }
        .navigationTitle("Jahresübersicht")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(action: onOpenAccount) {
                    Image(systemName: "person.crop.circle")
                }
                .accessibilityLabel("Konto")
            }
        }
        .task(id: store.selectedYear) {
            await loadYearlySummary()
        }
    }

    private var yearBar: some View {
        YearBar(
            selectedYear: store.selectedYear,
            onShift: { delta in
                Task { await store.shiftYear(by: delta) }
            },
            onSelect: { year in
                Task { await store.selectYear(year) }
            }
        )
    }

    private var loadingView: some View {
        VStack(spacing: 16) {
            yearBar
                .padding(.horizontal)
                .padding(.top, 8)
            Spacer()
            ProgressView("Jahresübersicht wird geladen…")
                .foregroundStyle(.secondary)
            Spacer()
        }
        .background(Color(.systemGroupedBackground))
    }

    private func errorView(message: String) -> some View {
        VStack(spacing: 0) {
            yearBar
                .padding(.horizontal)
                .padding(.top, 8)

            ContentUnavailableView {
                Label("Daten nicht verfügbar", systemImage: "wifi.exclamationmark")
            } description: {
                Text(message)
            } actions: {
                Button("Erneut laden") {
                    Task { await loadYearlySummary() }
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .background(Color(.systemGroupedBackground))
    }

    private var contentList: some View {
        List {
            Section {
                yearBar
                    .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
                    .listRowBackground(Color.clear)
            } footer: {
                Text("Gesamtwerte für alle Monate des Jahres \(String(store.selectedYear)).")
            }

            if let errorMessage {
                Section {
                    Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                }
            }

            if let yearlySummary, !yearlySummary.months.isEmpty {
                chartSection(months: yearlySummary.months)
                monthsSection(months: yearlySummary.months)
            }
        }
        .listStyle(.insetGrouped)
        .refreshable {
            await loadYearlySummary()
        }
    }

    private func chartSection(months: [MonthlyTotalsResponse]) -> some View {
        let bars = chartPoints(from: months)
        return Section("Verlauf \(String(store.selectedYear))") {
            Chart(bars) { point in
                BarMark(
                    x: .value("Monat", point.monthLabel),
                    y: .value("Betrag", point.amount)
                )
                .foregroundStyle(by: .value("Typ", point.series))
                .position(by: .value("Typ", point.series))
            }
            .chartForegroundStyleScale([
                "Einkommen": Color.accentColor,
                "Ausgaben": Color.red.opacity(0.8),
            ])
            .chartLegend(position: .top, alignment: .leading)
            .frame(height: 220)
            .padding(.vertical, 8)
        }
    }

    private func monthsSection(months: [MonthlyTotalsResponse]) -> some View {
        Section("Monate") {
            ForEach(months) { entry in
                if let ym = entry.yearMonth {
                    NavigationLink {
                        YearlyMonthDetailView(month: ym, store: store)
                    } label: {
                        monthRow(entry: entry, title: ym.displayTitle)
                    }
                } else {
                    monthRow(entry: entry, title: entry.month)
                }
            }
        }
    }

    private func monthRow(entry: MonthlyTotalsResponse, title: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title)
                    .font(.headline)
                Spacer()
                Text(FairshareCurrencyFormatter.format(entry.householdBudgetBalance))
                    .font(.headline)
                    .monospacedDigit()
                    .foregroundStyle(entry.householdBudgetBalance < .zero ? .red : .accentColor)
            }

            HStack {
                Text("Einkommen")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Text(FairshareCurrencyFormatter.format(entry.totalHouseholdIncome))
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }

            HStack {
                Text("Ausgaben")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Text(FairshareCurrencyFormatter.format(entry.totalHouseholdExpenditure))
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }

    private func loadYearlySummary() async {
        isLoading = true
        errorMessage = nil
        do {
            yearlySummary = try await store.fetchYearlySummary(year: store.selectedYear)
            isLoading = false
        } catch {
            isLoading = false
            errorMessage = error.localizedDescription
        }
    }

    private struct ChartPoint: Identifiable {
        let id: String
        let monthLabel: String
        let series: String
        let amount: Double
    }

    private static let shortMonths = [
        "Jan", "Feb", "Mär", "Apr", "Mai", "Jun",
        "Jul", "Aug", "Sep", "Okt", "Nov", "Dez",
    ]

    private func chartPoints(from months: [MonthlyTotalsResponse]) -> [ChartPoint] {
        months.flatMap { entry -> [ChartPoint] in
            let label: String
            if let ym = entry.yearMonth {
                label = Self.shortMonths[ym.month - 1]
            } else {
                label = entry.month
            }
            return [
                ChartPoint(
                    id: "\(entry.month)-in",
                    monthLabel: label,
                    series: "Einkommen",
                    amount: NSDecimalNumber(decimal: entry.totalHouseholdIncome).doubleValue
                ),
                ChartPoint(
                    id: "\(entry.month)-out",
                    monthLabel: label,
                    series: "Ausgaben",
                    amount: NSDecimalNumber(decimal: entry.totalHouseholdExpenditure).doubleValue
                ),
            ]
        }
    }
}

private struct YearlyMonthDetailView: View {
    let month: YearMonth
    @Bindable var store: BudgetStore

    @State private var summary: MonthlySummaryResponse?
    @State private var isLoading = false
    @State private var errorMessage: String?

    var body: some View {
        Group {
            if isLoading && summary == nil {
                ProgressView("Lade Details…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(.systemGroupedBackground))
            } else if let errorMessage, summary == nil {
                ContentUnavailableView {
                    Label("Keine Details verfügbar", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(errorMessage)
                } actions: {
                    Button("Erneut laden") {
                        Task { await loadDetail() }
                    }
                    .buttonStyle(.borderedProminent)
                }
            } else if let summary {
                detailList(summary: summary)
            }
        }
        .navigationTitle(month.displayTitle)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await loadDetail()
        }
    }

    private func detailList(summary: MonthlySummaryResponse) -> some View {
        let incomeGroups = OverviewGrouping.incomeGroups(from: summary)
        let expenseGroups = OverviewGrouping.expenseGroups(from: summary) { categoryId, fallbackName in
            store.categoryRank(id: categoryId, fallbackName: fallbackName)
        }

        return List {
            Section {
                AmountRow(
                    title: "Haushaltseinkommen",
                    amount: summary.totalHouseholdIncome
                )
                AmountRow(
                    title: "Haushaltsausgaben",
                    amount: summary.totalHouseholdExpenditure
                )
                AmountRow(
                    title: "Haushaltssaldo",
                    amount: summary.householdBudgetBalance,
                    isEmphasized: true,
                    amountColor: summary.householdBudgetBalance < .zero ? .red : .accentColor
                )
            } footer: {
                Text("* markiert Einmalposten in diesem Monat.")
            }

            if incomeGroups.isEmpty {
                Section("Einnahmen") {
                    Text("Keine Einnahmen in diesem Monat.")
                        .foregroundStyle(.secondary)
                }
            } else {
                ForEach(incomeGroups) { group in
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
            }

            if expenseGroups.isEmpty {
                Section("Ausgaben") {
                    Text("Keine Ausgaben in diesem Monat.")
                        .foregroundStyle(.secondary)
                }
            } else {
                ForEach(expenseGroups) { group in
                    Section("Ausgaben · \(group.name)") {
                        ForEach(group.categories) { category in
                            DisclosureGroup {
                                ForEach(category.items) { item in
                                    AmountRow(
                                        title: item.name,
                                        amount: item.amount,
                                        isEmphasized: item.highlight != .none,
                                        titleColor: highlightColor(item.highlight),
                                        amountColor: highlightColor(item.highlight),
                                        badgeText: item.isOneTime ? "*" : nil
                                    )
                                }
                            } label: {
                                AmountRow(
                                    title: category.name,
                                    amount: category.total,
                                    isEmphasized: category.highlight != .none,
                                    titleColor: highlightColor(category.highlight),
                                    amountColor: highlightColor(category.highlight)
                                )
                            }
                        }
                        AmountRow(
                            title: "\(group.name) Gesamt",
                            amount: group.total,
                            isEmphasized: true
                        )
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .refreshable {
            await loadDetail()
        }
    }

    private func highlightColor(_ highlight: OverviewAmountHighlight) -> Color? {
        switch highlight {
        case .none: return nil
        case .positive: return .green
        case .negative: return .red
        }
    }

    private func loadDetail() async {
        isLoading = true
        errorMessage = nil
        do {
            summary = try await store.fetchMonthlySummary(month: month)
            isLoading = false
        } catch {
            isLoading = false
            errorMessage = error.localizedDescription
        }
    }
}
