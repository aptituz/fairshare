// Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
// SPDX-License-Identifier: GPL-3.0-only

import SwiftUI

struct CostSharingView: View {
    @Bindable var store: BudgetStore
    let onOpenAccount: () -> Void

    var body: some View {
        Group {
            if store.isCostSplitLoading && store.costSplit == nil {
                loadingView
            } else if let errorMessage = store.errorMessage, store.costSplit == nil {
                errorUnavailableView(message: errorMessage)
            } else {
                contentList
            }
        }
        .navigationTitle("Kostenverteilung")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(action: onOpenAccount) {
                    Image(systemName: "person.crop.circle")
                }
                .accessibilityLabel("Konto")
            }
        }
        .task(id: store.selectedMonth) {
            if store.costSplit == nil {
                await store.loadCostSplit()
            }
        }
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

    private var loadingView: some View {
        VStack(spacing: 16) {
            monthBar
                .padding(.horizontal)
                .padding(.top, 8)

            Spacer()
            ProgressView("Kostenverteilung wird geladen…")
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
                    Task { await store.loadCostSplit() }
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .background(Color(.systemGroupedBackground))
    }

    private var contentList: some View {
        List {
            Section {
                monthBar
                    .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
                    .listRowBackground(Color.clear)
            } footer: {
                Text("Ausgleich der gemeinsamen Kosten, damit beide das gleiche Restbudget behalten.")
            }

            if let errorMessage = store.errorMessage {
                Section {
                    Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                }
            }

            if let summary = store.costSplit {
                highlightsSection(summary: summary)
                personSections(summary: summary)
                householdCostsSection(summary: summary)
            }
        }
        .listStyle(.insetGrouped)
        .refreshable {
            await store.loadCostSplit()
        }
        .overlay(alignment: .top) {
            if store.isCostSplitLoading && store.costSplit != nil {
                ProgressView()
                    .padding(8)
                    .background(.regularMaterial, in: Circle())
                    .padding(.top, 8)
            }
        }
    }

    private func highlightsSection(summary: MonthlyCostSplitResponse) -> some View {
        Section("Auf einen Blick") {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Budget pro Person")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text(FairshareCurrencyFormatter.format(summary.budgetPerPerson))
                        .font(.title2.bold())
                        .monospacedDigit()
                        .foregroundStyle(.tint)
                }
                Spacer()
                Image(systemName: "scale.3d")
                    .font(.title2)
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 4)

            ForEach(summary.costSplit) { entry in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(entry.name)
                            .font(.body.weight(.semibold))
                        Text("Überweisung an Gemeinschaftskonto")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 8)
                    Text(FairshareCurrencyFormatter.format(entry.personalContribution))
                        .font(.headline)
                        .monospacedDigit()
                        .layoutPriority(1)
                }
                .padding(.vertical, 2)
            }
        }
    }

    @ViewBuilder
    private func personSections(summary: MonthlyCostSplitResponse) -> some View {
        if summary.costSplit.isEmpty {
            Section("Personen") {
                Label("Bitte Personen anlegen.", systemImage: "person.2")
                    .foregroundStyle(.secondary)
            }
        } else {
            ForEach(summary.costSplit) { entry in
                Section(entry.name) {
                    AmountRow(
                        title: "Einnahmen",
                        amount: entry.personalIncome
                    )
                    AmountRow(
                        title: "Nötiger Selbstbehalt",
                        amount: entry.personalExpenses
                    )
                    AmountRow(
                        title: "Rücklagenanteil",
                        subtitle: "Überweisung an Rücklagenkonto sinnvoll",
                        amount: entry.personalReserveShare
                    )
                    AmountRow(
                        title: "Für Haushaltsgeld verwendbares Einkommen",
                        amount: entry.personalUsableIncome
                    )
                    AmountRow(
                        title: "Kostenanteil",
                        amount: entry.personalCostShare
                    )
                    AmountRow(
                        title: "Überweisung an Gemeinschaftskonto",
                        amount: entry.personalContribution,
                        isEmphasized: true,
                        useTintForAmount: true
                    )
                }
            }
        }
    }

    private func householdCostsSection(summary: MonthlyCostSplitResponse) -> some View {
        Section {
            AmountRow(
                title: "Gesamthaushaltseinkommen",
                amount: summary.totalHouseholdIncome,
                isEmphasized: true
            )
            AmountRow(
                title: "Haushaltseinkommen ohne ungeplante einmalige Einkünfte",
                amount: summary.totalHouseholdIncomeRecurring
            )
            AmountRow(
                title: "Gesamthaushaltsausgaben",
                amount: summary.totalHouseholdExpenditure
            )
            AmountRow(
                title: "Gemeinsame Haushaltsausgaben",
                amount: summary.sharedHouseholdExpenditureTotal
            )
            AmountRow(
                title: "Fällige Ausgaben (gemeinsam)",
                amount: summary.sharedHouseholdDueExpensesTotal
            )
            AmountRow(
                title: "Fällige Ausgaben (persönlich)",
                amount: summary.personalHouseholdDueExpensesTotal
            )
            AmountRow(
                title: "Rücklagenanteil",
                subtitle: "Überweisung an Rücklagenkonto sinnvoll",
                amount: summary.sharedHouseholdReserveShare
            )
            AmountRow(
                title: "Haushaltssaldo (gemeinsam)",
                amount: summary.sharedHouseholdBudgetBalanceWithoutOneTimeIncome
            )
            AmountRow(
                title: "Budget pro Person",
                amount: summary.budgetPerPerson,
                isEmphasized: true
            )
        } header: {
            Text("Gemeinsame Kosten")
        } footer: {
            Text("Berechnung auf Basis der persönlichen Einnahmen.")
        }
    }
}
