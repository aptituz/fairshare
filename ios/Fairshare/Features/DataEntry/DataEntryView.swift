// Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
// SPDX-License-Identifier: GPL-3.0-only

import Charts
import SwiftUI

enum DataEntryScope: Hashable, Identifiable {
    case shared
    case person(Int64)

    var id: String {
        switch self {
        case .shared: return "shared"
        case let .person(id): return "person-\(id)"
        }
    }

    var personId: Int64? {
        switch self {
        case .shared: return nil
        case let .person(id): return id
        }
    }
}

struct DataEntryView: View {
    @Bindable var store: BudgetStore
    let auth: AuthStore
    let onOpenAccount: () -> Void
    @State private var history = BudgetHistory()
    @State private var historyError = false
    @State private var refreshID = UUID()

    private var historyRequest: BudgetHistory.Request {
        BudgetHistory.Request(
            scope: auth.currentUser.map { StatementInbox.scope(server: auth.serverConfig.baseURLString, username: $0.username) },
            month: store.selectedMonth, owner: selectedScope.personId, type: selectedType,
            budgets: store.isBudgetItemsLoading ? [] : store.budgetItems, categories: store.categories,
            persons: store.persons, accounts: store.bankAccounts, refresh: refreshID)
    }

    @State private var selectedType: BudgetItemType = .expense
    @State private var selectedScope: DataEntryScope = .shared
    @State private var expenseYearlySummary: YearlyExpenseSummaryResponse?
    @State private var activeSheet: ActiveSheet?
    @State private var linkedDeletion: Int64?
    @State private var itemPendingDeletion: BudgetItemResponse?
    @State private var actionError: String?

    private enum ActiveSheet: Identifiable {
        case create
        case edit(BudgetItemResponse)
        case changeValue(BudgetItemResponse)
        case oneTimeChange(BudgetItemResponse)
        case suspend(BudgetItemResponse)
        case resume(BudgetItemResponse)
        case transactions(BudgetItemResponse)
        case history(BudgetItemResponse)
        case dueDates(BudgetItemResponse)
        case categoryCorrection

        var id: String {
            switch self {
            case .create: return "create"
            case let .edit(item): return "edit-\(item.id ?? 0)"
            case let .changeValue(item): return "change-\(item.id ?? 0)"
            case let .oneTimeChange(item): return "onetime-\(item.id ?? 0)"
            case let .suspend(item): return "suspend-\(item.id ?? 0)"
            case let .resume(item): return "resume-\(item.id ?? 0)"
            case let .transactions(item): return "transactions-\(item.id ?? 0)"
            case let .history(item): return "history-\(item.id ?? 0)"
            case let .dueDates(item): return "duedates-\(item.id ?? 0)"
            case .categoryCorrection: return "correction"
            }
        }
    }

    private var availableCategories: [CategoryResponse] {
        selectedType == .income ? store.incomeCategories : store.expenseCategories
    }

    private var currentScopeTitle: String {
        switch selectedScope {
        case .shared:
            return "Gemeinsam"
        case let .person(id):
            return store.persons.first(where: { $0.id == id })?.name ?? "Person"
        }
    }

    private var filteredItems: [BudgetItemResponse] {
        store.budgetItems.sorted {
            $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }

    private var budgetItemsReloadKey: String {
        "\(store.selectedMonth.apiString)-\(selectedScope.id)-\(selectedType.rawValue)"
    }

    private struct ExpenseCategorySection: Identifiable {
        let id: String
        let label: String
        let rank: Int
        let items: [BudgetItemResponse]
        let total: Decimal
    }

    private struct ExpenseCategoryBucket {
        let label: String
        let categoryId: Int64?
        var items: [BudgetItemResponse]
    }

    private var groupedExpenseSections: [ExpenseCategorySection] {
        var buckets: [String: ExpenseCategoryBucket] = [:]
        for item in filteredItems {
            let categoryId = item.categoryId
            let label = store.categoryName(for: categoryId)
            let key = categoryId.map { "cat-\($0)" } ?? "none-\(label)"
            var existing = buckets[key] ?? ExpenseCategoryBucket(label: label, categoryId: categoryId, items: [])
            existing.items.append(item)
            buckets[key] = existing
        }
        return buckets.map { key, value in
            let rank = store.categoryRank(id: value.categoryId, fallbackName: value.label)
            let sortedItems = value.items.sorted {
                $0.name.localizedStandardCompare($1.name) == .orderedAscending
            }
            let total = sortedItems.reduce(Decimal.zero) { $0 + $1.monthlyAmount }
            return ExpenseCategorySection(
                id: key,
                label: value.label,
                rank: rank,
                items: sortedItems,
                total: total
            )
        }
        .sorted { lhs, rhs in
            if lhs.rank != rhs.rank { return lhs.rank < rhs.rank }
            return lhs.label.localizedStandardCompare(rhs.label) == .orderedAscending
        }
    }

    private var expenseReloadKey: String {
        "\(store.selectedYear)-\(selectedScope.id)-\(selectedType.rawValue)-\(store.budgetItems.count)"
    }

    var body: some View {
        List {
            controlsSection

            if let errorMessage = actionError ?? store.errorMessage {
                Section {
                    Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                }
            }

            if selectedType == .expense, let summary = expenseYearlySummary, !summary.months.isEmpty {
                expenseChartSection(summary: summary)
            }

            itemsContent
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Datenerfassung")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        activeSheet = .create
                    } label: {
                        Label(
                            selectedType == .income ? "Einnahme hinzufügen" : "Ausgabe hinzufügen",
                            systemImage: "plus.circle"
                        )
                    }
                    if selectedType == .expense {
                        Button {
                            activeSheet = .categoryCorrection
                        } label: {
                            Label("Ist-Abweichung erfassen", systemImage: "slider.horizontal.below.rectangle")
                        }
                    }
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("Posten hinzufügen")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button(action: onOpenAccount) {
                    Image(systemName: "person.crop.circle")
                }
                .accessibilityLabel("Konto")
            }
        }
        .refreshable {
            await loadItems()
            await loadExpenseYearlySummary()
            refreshID = UUID()
        }
        .task(id: historyRequest) {
            let request = historyRequest
            history = BudgetHistory()
            historyError = false
            do {
                let values = try await BudgetHistory.load(request)
                guard !Task.isCancelled, request == historyRequest else { return }
                history = values
            } catch {
                if !Task.isCancelled && request == historyRequest { historyError = true }
            }
        }
        .task(id: budgetItemsReloadKey) {
            await loadItems()
        }
        .task(id: expenseReloadKey) {
            await loadExpenseYearlySummary()
        }
        .sheet(item: $activeSheet) { sheet in
            sheetView(for: sheet)
        }
        .confirmationDialog(
            "Budgetposten wirklich löschen?",
            isPresented: Binding(
                get: { itemPendingDeletion != nil },
                set: { if !$0 { itemPendingDeletion = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Löschen", role: .destructive) {
                if let item = itemPendingDeletion, let id = item.id {
                    Task { await deleteItem(id: id) }
                }
                itemPendingDeletion = nil
            }
            Button("Abbrechen", role: .cancel) {
                itemPendingDeletion = nil
            }
        }
        .alert(
            "Zuordnungen aufheben?",
            isPresented: Binding(
                get: { linkedDeletion != nil },
                set: { if !$0 { linkedDeletion = nil } }
            ), presenting: linkedDeletion
        ) { target in
            Button("Aufheben und Posten löschen", role: .destructive) {
                Task { await deleteItem(id: target, unassign: true) }
            }
            Button("Abbrechen", role: .cancel) {}
        } message: { _ in
            Text(
                "Diesem Budgetposten sind Umsätze oder Regeln zugeordnet. Die Umsätze bleiben erhalten. Ihre Zuordnung wird aufgehoben und die zugehörigen Regeln werden auch auf dem Server gelöscht."
            )
        }
    }

    private var controlsSection: some View {
        Section {
            MonthYearBar(
                selectedMonth: store.selectedMonth,
                onShift: { delta in
                    Task { await store.shiftMonth(by: delta) }
                },
                onSelect: { month in
                    Task { await store.selectMonth(month) }
                }
            )
            .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
            .listRowBackground(Color.clear)

            Picker("Typ", selection: $selectedType) {
                Text("Ausgaben").tag(BudgetItemType.expense)
                Text("Einnahmen").tag(BudgetItemType.income)
            }
            .pickerStyle(.segmented)
            .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
            .listRowBackground(Color.clear)

            Picker("Bereich", selection: $selectedScope) {
                Text("Gemeinsam").tag(DataEntryScope.shared)
                ForEach(store.sortedPersons) { person in
                    if let id = person.id {
                        Text(person.name).tag(DataEntryScope.person(id))
                    }
                }
            }
        } footer: {
            Text("Pflege wiederkehrende \(selectedType == .income ? "Einnahmen" : "Ausgaben") für \(currentScopeTitle).")
        }
    }

    private static let shortMonths = [
        "Jan", "Feb", "Mär", "Apr", "Mai", "Jun",
        "Jul", "Aug", "Sep", "Okt", "Nov", "Dez",
    ]

    private func expenseChartSection(summary: YearlyExpenseSummaryResponse) -> some View {
        let currentMonthStr = store.selectedMonth.apiString
        return Section("Ausgaben \(String(store.selectedYear)) (\(currentScopeTitle))") {
            Chart(summary.months) { entry in
                let label = entry.yearMonth.map { Self.shortMonths[$0.month - 1] } ?? entry.month
                BarMark(
                    x: .value("Monat", label),
                    y: .value("Betrag", NSDecimalNumber(decimal: entry.totalExpense).doubleValue)
                )
                .foregroundStyle(entry.month == currentMonthStr ? Color.red : Color.red.opacity(0.55))
                .cornerRadius(4)
            }
            .frame(height: 160)
            .padding(.vertical, 6)
        }
    }

    @ViewBuilder
    private var itemsContent: some View {
        if filteredItems.isEmpty {
            Section(selectedType == .income ? "Einnahmen" : "Ausgaben") {
                ContentUnavailableView {
                    Label(
                        selectedType == .income ? "Keine Einnahmen" : "Keine Ausgaben",
                        systemImage: selectedType == .income ? "arrow.down.left.circle" : "arrow.up.right.circle"
                    )
                } description: {
                    Text("Tippe auf +, um einen Posten für \(currentScopeTitle) hinzuzufügen.")
                } actions: {
                    Button(selectedType == .income ? "Einnahme hinzufügen" : "Ausgabe hinzufügen") {
                        activeSheet = .create
                    }
                    .buttonStyle(.borderedProminent)
                }
                .listRowBackground(Color.clear)
            }
        } else if selectedType == .expense {
            ForEach(groupedExpenseSections) { group in
                Section(group.label) {
                    ForEach(group.items) { item in
                        budgetItemRow(item, showMonthly: true)
                    }
                    AmountRow(
                        title: "\(group.label) Gesamt",
                        amount: group.total,
                        isEmphasized: true
                    )
                }
            }
        } else {
            Section("Einnahmen · \(currentScopeTitle)") {
                ForEach(filteredItems) { item in
                    budgetItemRow(item, showMonthly: false)
                }
            }
        }
    }

    private func budgetItemRow(_ item: BudgetItemResponse, showMonthly: Bool) -> some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(item.name)
                        .font(.body)
                        .foregroundStyle(item.suspendedForMonth ? .secondary : .primary)
                    if item.suspendedForMonth {
                        Text("Ausgesetzt")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(.orange.opacity(0.18), in: Capsule())
                            .foregroundStyle(.orange)
                    }
                }
                if showMonthly, let hint = item.frequencyHint {
                    Text(hint)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if showMonthly,
                    item.frequency != .monthly,
                    let nextDue = item.nextDueMonth,
                    let ym = YearMonth(apiString: nextDue)
                {
                    Text("Nächste Fälligkeit: \(ym.displayTitle)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 2) {
                Text(FairshareCurrencyFormatter.format(showMonthly ? item.monthlyAmount : item.amount))
                    .font(.body.weight(.medium))
                    .foregroundStyle(item.suspendedForMonth ? .secondary : .primary)
                if let id = item.id, let average = history.averages[id] {
                    let formatted = FairshareCurrencyFormatter.format(average)
                    Text("Ø 6 Mon. \(formatted)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .accessibilityLabel("Monatsdurchschnitt der sechs Vormonate: \(formatted)")
                }
            }
            .monospacedDigit()
            .layoutPriority(1)

            Menu {
                itemMenuButtons(for: item)
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .padding(.leading, 4)
            }
            .accessibilityLabel("Aktionen für \(item.name)")
        }
        .contentShape(Rectangle())
        .contextMenu {
            itemMenuButtons(for: item)
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(role: .destructive) {
                itemPendingDeletion = item
            } label: {
                Label("Löschen", systemImage: "trash")
            }
            Button {
                activeSheet = .edit(item)
            } label: {
                Label("Bearbeiten", systemImage: "pencil")
            }
            .tint(.blue)
        }
    }

    @ViewBuilder
    private func itemMenuButtons(for item: BudgetItemResponse) -> some View {
        Button {
            activeSheet = .transactions(item)
        } label: {
            Label("Buchungen", systemImage: "list.bullet.rectangle")
        }

        Button {
            activeSheet = .edit(item)
        } label: {
            Label("Bearbeiten", systemImage: "pencil")
        }

        if let id = item.id, item.personId != nil || !store.persons.isEmpty {
            Menu {
                if item.personId != nil {
                    Button("Gemeinsam") { Task { await moveItem(id: id, personId: nil) } }
                }
                ForEach(store.persons) { person in
                    if let personId = person.id, personId != item.personId {
                        Button(person.name) { Task { await moveItem(id: id, personId: personId) } }
                    }
                }
            } label: {
                Label("Budget neu zuweisen", systemImage: "wallet.bifold")
            }
            .disabled(store.isSaving)
        }

        Button {
            activeSheet = .changeValue(item)
        } label: {
            Label("Betrag ändern", systemImage: "arrow.left.arrow.right")
        }

        Button {
            activeSheet = .oneTimeChange(item)
        } label: {
            Label("Betrag einmalig ändern", systemImage: "calendar.badge.clock")
        }

        if selectedType == .expense && !item.suspendedForMonth {
            Button {
                activeSheet = .suspend(item)
            } label: {
                Label("Aussetzen", systemImage: "pause.circle")
            }
        }

        if item.suspendedForMonth {
            Button {
                activeSheet = .resume(item)
            } label: {
                Label("Fortsetzen", systemImage: "play.circle")
            }
        }

        Button {
            activeSheet = .history(item)
        } label: {
            Label("Historie", systemImage: "chart.xyaxis.line")
        }

        if item.hasDueDates {
            Button {
                activeSheet = .dueDates(item)
            } label: {
                Label("Fälligkeiten", systemImage: "calendar")
            }
        }

        Divider()

        Button(role: .destructive) {
            itemPendingDeletion = item
        } label: {
            Label("Löschen", systemImage: "trash")
        }
    }

    @ViewBuilder
    private func sheetView(for sheet: ActiveSheet) -> some View {
        switch sheet {
        case .create:
            BudgetItemFormSheet(
                store: store,
                type: selectedType,
                fixedPersonId: selectedScope.personId,
                editingItem: nil
            )
        case let .edit(item):
            BudgetItemFormSheet(
                store: store,
                type: selectedType,
                fixedPersonId: selectedScope.personId,
                editingItem: item
            )
        case let .changeValue(item):
            BudgetItemValueChangeSheet(store: store, item: item)
        case let .oneTimeChange(item):
            BudgetItemOneTimeChangeSheet(store: store, item: item)
        case let .suspend(item):
            BudgetItemSuspendSheet(store: store, item: item)
        case let .resume(item):
            BudgetItemResumeSheet(store: store, item: item)
        case let .transactions(item):
            BudgetTransactionsSheet(item: item, month: store.selectedMonth, history: history, failed: historyError)
        case let .history(item):
            BudgetItemHistorySheet(store: store, item: item)
        case let .dueDates(item):
            BudgetItemDueDatesSheet(store: store, item: item)
        case .categoryCorrection:
            CategoryCorrectionSheet(
                store: store,
                personId: selectedScope.personId
            )
        }
    }

    private func loadItems() async {
        await store.loadBudgetItems(
            type: selectedType,
            personId: selectedScope.personId,
            shared: selectedScope.personId == nil
        )
    }

    private func loadExpenseYearlySummary() async {
        guard selectedType == .expense else {
            expenseYearlySummary = nil
            return
        }
        do {
            expenseYearlySummary = try await store.fetchYearlyExpenses(
                year: store.selectedYear,
                personId: selectedScope.personId
            )
        } catch {
            // Non-blocking chart fetch; keep list usable.
            expenseYearlySummary = nil
        }
    }

    private func moveItem(id: Int64, personId: Int64?) async {
        actionError = nil
        do {
            try await store.moveBudgetItem(id: id, personId: personId)
            await loadExpenseYearlySummary()
        } catch {
            actionError = error.localizedDescription
        }
    }

    private func deleteItem(id: Int64, unassign: Bool = false) async {
        actionError = nil
        do {
            try await store.deleteBudgetItem(id: id, unassign: unassign)
            await loadExpenseYearlySummary()
        } catch BudgetStore.DeletionConflict.assigned {
            linkedDeletion = id
        } catch {
            actionError = error.localizedDescription
        }
    }
}

private struct BudgetTransactionsSheet: View {
    @Environment(\.dismiss) private var dismiss
    let item: BudgetItemResponse
    let month: YearMonth
    let history: BudgetHistory
    let failed: Bool

    var body: some View {
        NavigationStack {
            Group {
                if failed {
                    ContentUnavailableView("Buchungen konnten nicht geladen werden", systemImage: "exclamationmark.triangle")
                } else if let id = item.id, let groups = history.transactions[id] {
                    List {
                        if let average = history.averages[id] {
                            AmountRow(title: "Ø der sechs Vormonate", amount: average)
                        }
                        ForEach(0...6, id: \.self) { offset in
                            let period = month.adding(months: -offset)
                            let rows = groups[period.apiString] ?? []
                            if offset == 0 || !rows.isEmpty {
                                Section {
                                    if rows.isEmpty {
                                        Text("Keine zugeordneten Buchungen").foregroundStyle(.secondary)
                                    }
                                    ForEach(rows.indices, id: \.self) { index in
                                        BookingDisclosureRow(item: rows[index])
                                    }
                                } header: {
                                    HStack {
                                        Text(verbatim: period.displayTitle)
                                        Spacer()
                                        if !rows.isEmpty {
                                            Text(FairshareCurrencyFormatter.format(BudgetHistory.net(rows, type: item.type)))
                                                .monospacedDigit()
                                        }
                                    }
                                }
                            }
                        }
                    }
                } else {
                    ContentUnavailableView(
                        "Keine zugeordneten Buchungen", systemImage: "list.bullet.rectangle",
                        description: Text("Für \(month.displayTitle) und die sechs Vormonate."))
                }
            }
            .navigationTitle(item.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") { dismiss() }
                }
            }
        }
    }
}
