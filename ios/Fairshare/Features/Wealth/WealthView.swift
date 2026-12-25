// Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
// SPDX-License-Identifier: GPL-3.0-only

import Charts
import SwiftUI

struct WealthView: View {
    @Bindable var store: BudgetStore
    let onOpenAccount: () -> Void

    @State private var summaryData: [SavingsAccountBalanceSummaryResponse] = []
    @State private var monthlyBalances: [SavingsAccountBalanceMonthResponse] = []
    @State private var isLoading = false
    @State private var errorMessage: String?

    @State private var singleBalanceSheetTarget: BalanceEditContext?
    @State private var isBulkSheetPresented = false
    @State private var balancePendingDeletion: SavingsAccountBalanceResponse?

    private struct BalanceEditContext: Identifiable {
        let id = UUID()
        let editingBalance: SavingsAccountBalanceResponse?
    }

    private var currentTotalBalance: Decimal {
        summaryData.last?.totalBalance ?? .zero
    }

    private var sortedMonthlyBalances: [SavingsAccountBalanceMonthResponse] {
        monthlyBalances.sorted { $0.month > $1.month }
    }

    var body: some View {
        Group {
            if isLoading && summaryData.isEmpty && monthlyBalances.isEmpty {
                loadingView
            } else if let errorMessage, summaryData.isEmpty && monthlyBalances.isEmpty {
                errorView(message: errorMessage)
            } else {
                contentList
            }
        }
        .navigationTitle("Vermögen")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        singleBalanceSheetTarget = BalanceEditContext(editingBalance: nil)
                    } label: {
                        Label("Kontostand erfassen", systemImage: "plus.circle")
                    }
                    Button {
                        isBulkSheetPresented = true
                    } label: {
                        Label("Alle Kontostände erfassen", systemImage: "square.stack.3d.up")
                    }
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("Kontostand hinzufügen")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button(action: onOpenAccount) {
                    Image(systemName: "person.crop.circle")
                }
                .accessibilityLabel("Konto")
            }
        }
        .sheet(item: $singleBalanceSheetTarget) { context in
            BalanceFormSheet(
                store: store,
                editingBalance: context.editingBalance,
                onSaved: {
                    Task { await loadWealth() }
                }
            )
        }
        .sheet(isPresented: $isBulkSheetPresented) {
            BulkBalancesSheet(
                store: store,
                onSaved: {
                    Task { await loadWealth() }
                }
            )
        }
        .confirmationDialog(
            "Kontostand wirklich löschen?",
            isPresented: Binding(
                get: { balancePendingDeletion != nil },
                set: { if !$0 { balancePendingDeletion = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Löschen", role: .destructive) {
                if let target = balancePendingDeletion, let id = target.id {
                    Task { await deleteBalance(id: id) }
                }
                balancePendingDeletion = nil
            }
            Button("Abbrechen", role: .cancel) {
                balancePendingDeletion = nil
            }
        }
        .task(id: store.selectedYear) {
            await loadWealth()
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
            ProgressView("Vermögensdaten werden geladen…")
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
                    Task { await loadWealth() }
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
                Text("Behalte den Gesamtstand deiner Sparkonten im Blick.")
            }

            if let errorMessage {
                Section {
                    Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                }
            }

            Section("Gesamtstand") {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Aktueller Gesamtstand")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Text(FairshareCurrencyFormatter.format(currentTotalBalance))
                            .font(.title2.bold())
                            .monospacedDigit()
                            .foregroundStyle(.tint)
                    }
                    Spacer()
                    Image(systemName: "chart.line.uptrend.xyaxis")
                        .font(.title2)
                        .foregroundStyle(.tint)
                        .accessibilityHidden(true)
                }
                .padding(.vertical, 4)
            }

            if !summaryData.isEmpty {
                chartSection
            }

            if sortedMonthlyBalances.isEmpty {
                Section("Kontostände") {
                    Label("Noch keine Kontostände für \(String(store.selectedYear)) vorhanden.", systemImage: "banknote")
                        .foregroundStyle(.secondary)
                }
            } else {
                ForEach(sortedMonthlyBalances) { group in
                    monthSection(group)
                }
            }
        }
        .listStyle(.insetGrouped)
        .refreshable {
            await loadWealth()
        }
    }

    private var chartSection: some View {
        let points = chartPoints(from: summaryData)
        return Section("Verlauf \(String(store.selectedYear))") {
            Chart(points) { point in
                LineMark(
                    x: .value("Monat", point.monthLabel),
                    y: .value("Betrag", point.amount)
                )
                .foregroundStyle(by: .value("Reihe", point.series))
                .lineStyle(
                    point.isExpected
                        ? StrokeStyle(lineWidth: 2, dash: [6, 4])
                        : StrokeStyle(lineWidth: 2.5)
                )

                PointMark(
                    x: .value("Monat", point.monthLabel),
                    y: .value("Betrag", point.amount)
                )
                .foregroundStyle(by: .value("Reihe", point.series))
                .symbolSize(24)
            }
            .chartForegroundStyleScale([
                "Gesamtstand": Color.blue,
                "Erwarteter Verlauf": Color.green,
            ])
            .chartLegend(position: .top, alignment: .leading)
            .frame(height: 220)
            .padding(.vertical, 8)
        }
    }

    private func monthSection(_ group: SavingsAccountBalanceMonthResponse) -> some View {
        let sectionTitle = group.yearMonth?.displayTitle ?? group.month
        let isMuted = group.balances.isEmpty
        return Section(sectionTitle) {
            ForEach(group.balances, id: \.stableId) { balance in
                Button {
                    if balance.id != nil {
                        singleBalanceSheetTarget = BalanceEditContext(editingBalance: balance)
                    }
                } label: {
                    AmountRow(
                        title: store.savingsAccountName(for: balance.savingsAccountId),
                        subtitle: ISODateHelper.displayDate(balance.balanceDate),
                        amount: balance.balanceAmount
                    )
                }
                .foregroundStyle(.primary)
                .disabled(balance.id == nil)
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    if balance.id != nil {
                        Button(role: .destructive) {
                            balancePendingDeletion = balance
                        } label: {
                            Label("Löschen", systemImage: "trash")
                        }
                        Button {
                            singleBalanceSheetTarget = BalanceEditContext(editingBalance: balance)
                        } label: {
                            Label("Bearbeiten", systemImage: "pencil")
                        }
                        .tint(.blue)
                    }
                }
            }

            AmountRow(
                title: "Monatsende gesamt",
                amount: group.totalBalance,
                isEmphasized: true,
                titleColor: isMuted ? .secondary : nil,
                amountColor: isMuted ? .secondary : nil
            )

            AmountRow(
                title: "Erwartete Sparrate",
                subtitle: "basierend auf Haushaltssaldo",
                amount: group.expectedMonthlySavings,
                titleColor: isMuted ? .secondary : nil,
                amountColor: isMuted ? .secondary : nil
            )

            AmountRow(
                title: "Tatsächliche Sparrate",
                amount: group.actualMonthlySavings,
                titleColor: isMuted ? .secondary : nil,
                amountColor: actualSavingsColor(group.actualMonthlySavings, isMuted: isMuted)
            )
        }
    }

    private func actualSavingsColor(_ value: Decimal?, isMuted: Bool) -> Color? {
        guard let value else { return .secondary }
        if isMuted { return .secondary }
        if value < .zero { return .red }
        if value > .zero { return .green }
        return nil
    }

    private func loadWealth() async {
        isLoading = true
        errorMessage = nil
        do {
            async let summary = store.fetchWealthSummary(year: store.selectedYear)
            async let balances = store.fetchWealthBalances(year: store.selectedYear)
            let (summaryResult, balancesResult) = try await (summary, balances)
            summaryData = summaryResult
            monthlyBalances = balancesResult
            isLoading = false
        } catch {
            isLoading = false
            errorMessage = error.localizedDescription
        }
    }

    private func deleteBalance(id: Int64) async {
        do {
            try await store.deleteSavingsAccountBalance(id: id)
            await loadWealth()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private struct WealthChartPoint: Identifiable {
        let id: String
        let monthLabel: String
        let series: String
        let amount: Double
        let isExpected: Bool
    }

    private static let shortMonths = [
        "Jan", "Feb", "Mär", "Apr", "Mai", "Jun",
        "Jul", "Aug", "Sep", "Okt", "Nov", "Dez",
    ]

    private func chartPoints(from entries: [SavingsAccountBalanceSummaryResponse]) -> [WealthChartPoint] {
        entries.flatMap { entry -> [WealthChartPoint] in
            let label: String
            if let ym = entry.yearMonth {
                label = Self.shortMonths[ym.month - 1]
            } else {
                label = entry.month
            }
            return [
                WealthChartPoint(
                    id: "\(entry.month)-total",
                    monthLabel: label,
                    series: "Gesamtstand",
                    amount: NSDecimalNumber(decimal: entry.totalBalance).doubleValue,
                    isExpected: false
                ),
                WealthChartPoint(
                    id: "\(entry.month)-expected",
                    monthLabel: label,
                    series: "Erwarteter Verlauf",
                    amount: NSDecimalNumber(decimal: entry.expectedBalance).doubleValue,
                    isExpected: true
                ),
            ]
        }
    }
}

private struct BalanceFormSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var store: BudgetStore
    let editingBalance: SavingsAccountBalanceResponse?
    let onSaved: () -> Void

    @State private var selectedAccountId: Int64?
    @State private var date: Date
    @State private var amountText: String
    @State private var errorMessage: String?
    @State private var isSaving = false

    init(
        store: BudgetStore,
        editingBalance: SavingsAccountBalanceResponse?,
        onSaved: @escaping () -> Void
    ) {
        self.store = store
        self.editingBalance = editingBalance
        self.onSaved = onSaved

        let defaultDate =
            ISODateHelper.date(from: editingBalance?.balanceDate)
            ?? ISODateHelper.date(from: ISODateHelper.monthStartISOString(for: store.selectedMonth))
            ?? Date()
        _date = State(initialValue: defaultDate)
        _selectedAccountId = State(initialValue: editingBalance?.savingsAccountId)
        _amountText = State(initialValue: DecimalInputParser.formatForInput(editingBalance?.balanceAmount))
    }

    private var isoDate: String {
        ISODateHelper.isoString(from: date)
    }

    private var availableAccounts: [SavingsAccountResponse] {
        store.savingsAccounts.filter { $0.isActive(on: isoDate) }
    }

    private var canSave: Bool {
        selectedAccountId != nil && DecimalInputParser.parse(amountText) != nil && !isSaving
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Kontostand") {
                    DatePicker("Datum", selection: $date, displayedComponents: .date)

                    if availableAccounts.isEmpty {
                        Text("Keine aktiven Sparkonten für dieses Datum.")
                            .foregroundStyle(.secondary)
                    } else {
                        Picker("Sparkonto", selection: $selectedAccountId) {
                            Text("Bitte wählen").tag(Optional<Int64>.none)
                            ForEach(availableAccounts) { account in
                                if let id = account.id {
                                    Text(account.name).tag(Optional(id))
                                }
                            }
                        }
                    }

                    TextField("Kontostand (€)", text: $amountText)
                        .keyboardType(.decimalPad)
                }

                if let errorMessage {
                    Section {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle(editingBalance == nil ? "Kontostand erfassen" : "Kontostand bearbeiten")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Speichern") { save() }
                        .disabled(!canSave)
                }
            }
            .onAppear {
                if selectedAccountId == nil {
                    selectedAccountId = availableAccounts.first?.id
                }
            }
            .onChange(of: isoDate) { _, _ in
                if let current = selectedAccountId,
                    !availableAccounts.contains(where: { $0.id == current })
                {
                    selectedAccountId = availableAccounts.first?.id
                }
            }
        }
    }

    private func save() {
        guard let accountId = selectedAccountId,
            let amount = DecimalInputParser.parse(amountText)
        else {
            return
        }
        errorMessage = nil
        isSaving = true
        Task {
            defer { isSaving = false }
            do {
                try await store.createSavingsAccountBalance(
                    accountId: accountId,
                    date: isoDate,
                    amount: amount
                )
                onSaved()
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}

private struct BulkBalancesSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var store: BudgetStore
    let onSaved: () -> Void

    @State private var date: Date
    @State private var amountsByAccountId: [Int64: String] = [:]
    @State private var errorMessage: String?
    @State private var isSaving = false

    init(store: BudgetStore, onSaved: @escaping () -> Void) {
        self.store = store
        self.onSaved = onSaved
        let defaultDate =
            ISODateHelper.date(from: ISODateHelper.monthStartISOString(for: store.selectedMonth))
            ?? Date()
        _date = State(initialValue: defaultDate)
    }

    private var isoDate: String {
        ISODateHelper.isoString(from: date)
    }

    private var availableAccounts: [SavingsAccountResponse] {
        store.savingsAccounts.filter { $0.isActive(on: isoDate) }
    }

    private var filledEntries: [SavingsAccountBalanceInput] {
        availableAccounts.compactMap { account in
            guard let id = account.id,
                let text = amountsByAccountId[id],
                let value = DecimalInputParser.parse(text)
            else {
                return nil
            }
            return SavingsAccountBalanceInput(savingsAccountId: id, balanceAmount: value)
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("Datum", selection: $date, displayedComponents: .date)
                }

                Section("Sparkonten") {
                    if availableAccounts.isEmpty {
                        Text("Keine aktiven Sparkonten für dieses Datum.")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(availableAccounts) { account in
                            if let id = account.id {
                                HStack {
                                    Text(account.name)
                                    Spacer()
                                    TextField(
                                        "0,00 €",
                                        text: Binding(
                                            get: { amountsByAccountId[id] ?? "" },
                                            set: { amountsByAccountId[id] = $0 }
                                        )
                                    )
                                    .keyboardType(.decimalPad)
                                    .multilineTextAlignment(.trailing)
                                    .frame(maxWidth: 140)
                                }
                            }
                        }
                    }
                }

                if let errorMessage {
                    Section {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("Alle Kontostände")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Speichern") { save() }
                        .disabled(filledEntries.isEmpty || isSaving)
                }
            }
        }
    }

    private func save() {
        let entries = filledEntries
        guard !entries.isEmpty else { return }
        errorMessage = nil
        isSaving = true
        Task {
            defer { isSaving = false }
            do {
                try await store.createSavingsAccountBalancesBulk(date: isoDate, entries: entries)
                onSaved()
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}
