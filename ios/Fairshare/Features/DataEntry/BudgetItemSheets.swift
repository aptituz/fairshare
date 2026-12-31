// Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
// SPDX-License-Identifier: GPL-3.0-only

import Charts
import SwiftUI

// MARK: - Create / Edit Budget Item

struct BudgetItemFormSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var store: BudgetStore
    let type: BudgetItemType
    let fixedPersonId: Int64?
    let editingItem: BudgetItemResponse?
    let contextNote: String?
    let onCreated: ((BudgetItemResponse) -> Void)?

    private enum Field {
        case name
        case amount
        case newCategory
    }

    @FocusState private var focusedField: Field?
    @State private var name: String
    @State private var amountText: String
    @State private var frequency: BudgetFrequency
    @State private var oneTimeMonth: YearMonth
    @State private var startMonth: YearMonth
    @State private var endMonth: YearMonth?
    @State private var dueDate: YearMonth?
    @State private var selectedCategoryId: Int64?
    @State private var newCategoryName = ""
    @State private var isCreatingCategory = false
    @State private var showOverrideConfirmation = false
    @State private var isSaving = false
    @State private var errorMessage: String?

    init(
        store: BudgetStore,
        type: BudgetItemType,
        fixedPersonId: Int64?,
        editingItem: BudgetItemResponse?,
        prefillName: String? = nil,
        prefillAmount: Decimal? = nil,
        prefillCategoryId: Int64? = nil,
        prefillFrequency: BudgetFrequency? = nil,
        prefillMonth: YearMonth? = nil,
        contextNote: String? = nil,
        onCreated: ((BudgetItemResponse) -> Void)? = nil
    ) {
        self.store = store
        self.type = type
        self.fixedPersonId = fixedPersonId
        self.editingItem = editingItem
        self.contextNote = contextNote
        self.onCreated = onCreated

        let fallbackMonth = prefillMonth ?? store.selectedMonth
        _name = State(initialValue: editingItem?.name ?? prefillName ?? "")
        if let editingItem {
            _amountText = State(initialValue: DecimalInputParser.formatForInput(editingItem.amount))
        } else if let prefillAmount {
            let formatter = NumberFormatter()
            formatter.locale = Locale(identifier: "de_DE")
            formatter.numberStyle = .decimal
            formatter.usesGroupingSeparator = false
            formatter.minimumFractionDigits = 2
            formatter.maximumFractionDigits = 2
            _amountText = State(
                initialValue: formatter.string(from: prefillAmount as NSDecimalNumber) ?? DecimalInputParser.formatForInput(prefillAmount))
        } else {
            _amountText = State(initialValue: "")
        }
        _frequency = State(initialValue: editingItem?.frequency ?? prefillFrequency ?? .monthly)
        _oneTimeMonth = State(initialValue: ISODateHelper.yearMonth(from: editingItem?.startDate) ?? fallbackMonth)
        _startMonth = State(initialValue: ISODateHelper.yearMonth(from: editingItem?.startDate) ?? fallbackMonth)
        _endMonth = State(initialValue: ISODateHelper.yearMonth(from: editingItem?.endDate))
        _dueDate = State(initialValue: editingItem?.dueDate.flatMap { YearMonth(apiString: $0) })
        _selectedCategoryId = State(initialValue: editingItem?.categoryId ?? prefillCategoryId)
    }

    private var categories: [CategoryResponse] {
        type == .income ? store.incomeCategories : store.expenseCategories
    }

    private var showNameField: Bool {
        type != .income
    }

    private var derivedName: String {
        if showNameField {
            return name.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let selectedCategoryId,
            let match = categories.first(where: { $0.id == selectedCategoryId })
        {
            return match.name
        }
        return editingItem?.name ?? ""
    }

    private var canSave: Bool {
        !derivedName.isEmpty && DecimalInputParser.parse(amountText) != nil && !isSaving
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if showNameField {
                        LabeledContent("Name") {
                            TextField(type == .income ? "z. B. Gehalt" : "z. B. Miete", text: $name)
                                .multilineTextAlignment(.trailing)
                                .focused($focusedField, equals: .name)
                        }
                    }

                    LabeledContent("Betrag") {
                        HStack(spacing: 4) {
                            TextField("0,00", text: $amountText)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                                .focused($focusedField, equals: .amount)
                            Text("€")
                                .foregroundStyle(.secondary)
                        }
                    }

                    Picker("Frequenz", selection: $frequency) {
                        ForEach(BudgetFrequency.selectableCases, id: \.self) { option in
                            Text(option.displayLabel).tag(option)
                        }
                    }
                } header: {
                    Text("Details")
                } footer: {
                    if let contextNote {
                        Text(contextNote)
                    }
                }

                Section("Kategorie") {
                    Picker("Kategorie", selection: $selectedCategoryId) {
                        Text("Keine Kategorie").tag(Optional<Int64>.none)
                        ForEach(categories) { category in
                            if let id = category.id {
                                Text(category.name).tag(Optional(id))
                            }
                        }
                    }

                    HStack {
                        TextField("Neue Kategorie erstellen", text: $newCategoryName)
                            .focused($focusedField, equals: .newCategory)
                        Button("Erstellen") {
                            Task { await createInlineCategory() }
                        }
                        .disabled(
                            newCategoryName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                || isCreatingCategory
                        )
                    }
                }

                Section("Zeitraum") {
                    if frequency == .oneTime {
                        YearMonthFormPicker(title: "Monat", selection: $oneTimeMonth)
                    } else {
                        if frequency.supportsDueDate {
                            OptionalYearMonthFormPicker(
                                title: "Fällig ab",
                                selection: $dueDate,
                                defaultMonth: startMonth
                            )
                        }
                        YearMonthFormPicker(title: "Ab", selection: $startMonth)
                        OptionalYearMonthFormPicker(
                            title: "Bis",
                            selection: $endMonth,
                            defaultMonth: startMonth
                        )
                    }
                }

                if let errorMessage {
                    Section {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(
                editingItem == nil
                    ? (type == .income ? "Neue Einnahme" : "Neue Ausgabe")
                    : "Bearbeiten"
            )
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Speichern") { handleSaveTap() }
                        .disabled(!canSave)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Fertig") { focusedField = nil }
                }
            }
            .onChange(of: frequency) { _, newValue in
                if !newValue.supportsDueDate {
                    dueDate = nil
                }
            }
            .confirmationDialog(
                "Soll der geänderte Betrag nur für den aktuellen Monat gelten?",
                isPresented: $showOverrideConfirmation,
                titleVisibility: .visible
            ) {
                Button("Nur aktueller Monat") {
                    Task { await saveEdit(overrideForCurrentMonth: true) }
                }
                Button("Dauerhaft") {
                    Task { await saveEdit(overrideForCurrentMonth: false) }
                }
                Button("Abbrechen", role: .cancel) {}
            }
        }
    }

    private func createInlineCategory() async {
        let trimmed = newCategoryName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if let existing = categories.first(where: { $0.name.lowercased() == trimmed.lowercased() }),
            let id = existing.id
        {
            selectedCategoryId = id
            newCategoryName = ""
            return
        }
        isCreatingCategory = true
        defer { isCreatingCategory = false }
        do {
            let created = try await store.createCategory(type: type, name: trimmed)
            selectedCategoryId = created.id
            newCategoryName = ""
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func handleSaveTap() {
        guard let amount = DecimalInputParser.parse(amountText) else { return }
        if let editingItem, type == .expense, amount != editingItem.amount {
            showOverrideConfirmation = true
            return
        }
        Task {
            if editingItem != nil {
                await saveEdit(overrideForCurrentMonth: false)
            } else {
                await saveNew()
            }
        }
    }

    private func saveNew() async {
        guard let amount = DecimalInputParser.parse(amountText) else { return }
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }

        let startISO =
            frequency == .oneTime
            ? ISODateHelper.monthStartISOString(for: oneTimeMonth)
            : ISODateHelper.monthStartISOString(for: startMonth)
        let endISO =
            frequency == .oneTime
            ? nil
            : endMonth.map { ISODateHelper.monthEndISOString(for: $0) }

        do {
            let created = try await store.createBudgetItem(
                CreateBudgetItemRequest(
                    name: derivedName,
                    amount: amount,
                    type: type,
                    categoryId: selectedCategoryId,
                    personId: fixedPersonId,
                    frequency: frequency,
                    planned: nil,
                    startDate: startISO,
                    endDate: endISO,
                    dueDate: frequency.supportsDueDate ? dueDate?.apiString : nil
                )
            )
            onCreated?(created)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func saveEdit(overrideForCurrentMonth: Bool) async {
        guard let editingItem,
            let id = editingItem.id,
            let amount = DecimalInputParser.parse(amountText)
        else { return }

        isSaving = true
        errorMessage = nil
        defer { isSaving = false }

        do {
            if overrideForCurrentMonth {
                try await store.changeBudgetItemValue(
                    id: id,
                    amount: amount,
                    startMonth: store.selectedMonth,
                    endMonth: store.selectedMonth
                )
            } else {
                let startISO =
                    frequency == .oneTime
                    ? ISODateHelper.monthStartISOString(for: oneTimeMonth)
                    : ISODateHelper.monthStartISOString(for: startMonth)
                let endISO =
                    frequency == .oneTime
                    ? nil
                    : endMonth.map { ISODateHelper.monthEndISOString(for: $0) }

                try await store.updateBudgetItem(
                    id: id,
                    UpdateBudgetItemRequest(
                        name: derivedName,
                        amount: amount,
                        categoryId: selectedCategoryId,
                        personId: fixedPersonId,
                        frequency: frequency,
                        planned: nil,
                        startDate: startISO,
                        endDate: endISO,
                        dueDate: frequency.supportsDueDate ? dueDate?.apiString : nil
                    )
                )
            }
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - Value Change

struct BudgetItemValueChangeSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var store: BudgetStore
    let item: BudgetItemResponse

    @State private var amountText: String
    @State private var startMonth: YearMonth
    @State private var endMonth: YearMonth?
    @State private var isSaving = false
    @State private var errorMessage: String?

    init(store: BudgetStore, item: BudgetItemResponse) {
        self.store = store
        self.item = item
        _amountText = State(initialValue: DecimalInputParser.formatForInput(item.amount))
        _startMonth = State(initialValue: store.selectedMonth)
        _endMonth = State(initialValue: nil)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(item.name) {
                    TextField("Neuer Betrag (€)", text: $amountText)
                        .keyboardType(.decimalPad)
                    YearMonthFormPicker(title: "Gültig ab", selection: $startMonth)
                    OptionalYearMonthFormPicker(
                        title: "Gültig bis (optional)",
                        selection: $endMonth,
                        defaultMonth: startMonth
                    )
                }

                if let errorMessage {
                    Section {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("Betrag ändern")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Speichern") { save() }
                        .disabled(DecimalInputParser.parse(amountText) == nil || isSaving)
                }
            }
        }
    }

    private func save() {
        guard let id = item.id, let amount = DecimalInputParser.parse(amountText) else { return }
        isSaving = true
        errorMessage = nil
        Task {
            defer { isSaving = false }
            do {
                try await store.changeBudgetItemValue(
                    id: id,
                    amount: amount,
                    startMonth: startMonth,
                    endMonth: endMonth
                )
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}

// MARK: - One-Time Change

struct BudgetItemOneTimeChangeSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var store: BudgetStore
    let item: BudgetItemResponse

    @State private var amountText: String
    @State private var month: YearMonth
    @State private var isSaving = false
    @State private var errorMessage: String?

    init(store: BudgetStore, item: BudgetItemResponse) {
        self.store = store
        self.item = item
        _amountText = State(initialValue: DecimalInputParser.formatForInput(item.amount))
        _month = State(initialValue: store.selectedMonth)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(item.name) {
                    TextField("Neuer Betrag (€)", text: $amountText)
                        .keyboardType(.decimalPad)
                    YearMonthFormPicker(title: "Monat", selection: $month)
                }

                if let errorMessage {
                    Section {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("Betrag einmalig ändern")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Speichern") { save() }
                        .disabled(DecimalInputParser.parse(amountText) == nil || isSaving)
                }
            }
        }
    }

    private func save() {
        guard let id = item.id, let amount = DecimalInputParser.parse(amountText) else { return }
        isSaving = true
        errorMessage = nil
        Task {
            defer { isSaving = false }
            do {
                try await store.changeBudgetItemValue(
                    id: id,
                    amount: amount,
                    startMonth: month,
                    endMonth: month
                )
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}

// MARK: - Suspend / Resume

struct BudgetItemSuspendSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var store: BudgetStore
    let item: BudgetItemResponse

    @State private var startMonth: YearMonth
    @State private var endMonth: YearMonth?
    @State private var isSaving = false
    @State private var errorMessage: String?

    init(store: BudgetStore, item: BudgetItemResponse) {
        self.store = store
        self.item = item
        _startMonth = State(initialValue: store.selectedMonth)
        _endMonth = State(initialValue: nil)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(item.name) {
                    YearMonthFormPicker(title: "Aussetzen ab", selection: $startMonth)
                    OptionalYearMonthFormPicker(
                        title: "Aussetzen bis (optional)",
                        selection: $endMonth,
                        defaultMonth: startMonth
                    )
                }

                if let errorMessage {
                    Section {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("Posten aussetzen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Aussetzen") { save() }
                        .disabled(isSaving)
                }
            }
        }
    }

    private func save() {
        guard let id = item.id else { return }
        isSaving = true
        errorMessage = nil
        Task {
            defer { isSaving = false }
            do {
                try await store.suspendBudgetItem(id: id, startMonth: startMonth, endMonth: endMonth)
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}

struct BudgetItemResumeSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var store: BudgetStore
    let item: BudgetItemResponse

    @State private var startMonth: YearMonth
    @State private var isSaving = false
    @State private var errorMessage: String?

    init(store: BudgetStore, item: BudgetItemResponse) {
        self.store = store
        self.item = item
        _startMonth = State(initialValue: store.selectedMonth)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(item.name) {
                    YearMonthFormPicker(title: "Fortsetzen ab", selection: $startMonth)
                }

                if let errorMessage {
                    Section {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("Posten fortsetzen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fortsetzen") { save() }
                        .disabled(isSaving)
                }
            }
        }
    }

    private func save() {
        guard let id = item.id else { return }
        isSaving = true
        errorMessage = nil
        Task {
            defer { isSaving = false }
            do {
                try await store.resumeBudgetItem(id: id, startMonth: startMonth)
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}

// MARK: - Category Correction

struct CategoryCorrectionSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var store: BudgetStore
    let personId: Int64?

    @State private var selectedCategoryId: Int64?
    @State private var actualAmountText = ""
    @State private var isSaving = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Kategorie", selection: $selectedCategoryId) {
                        Text("Bitte wählen").tag(Optional<Int64>.none)
                        ForEach(store.expenseCategories) { category in
                            if let id = category.id {
                                Text(category.name).tag(Optional(id))
                            }
                        }
                    }

                    TextField("Ist-Betrag (€)", text: $actualAmountText)
                        .keyboardType(.decimalPad)
                } header: {
                    Text(store.selectedMonth.displayTitle)
                } footer: {
                    Text(
                        "Erstellt eine einmalige Korrektur für den gewählten Monat basierend auf dem tatsächlichen Gesamtbetrag der Kategorie."
                    )
                }

                if let errorMessage {
                    Section {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("Ist-Abweichung erfassen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Erfassen") { save() }
                        .disabled(
                            selectedCategoryId == nil
                                || DecimalInputParser.parse(actualAmountText) == nil
                                || isSaving
                        )
                }
            }
            .onAppear {
                if selectedCategoryId == nil {
                    selectedCategoryId = store.expenseCategories.first?.id
                }
            }
        }
    }

    private func save() {
        guard let categoryId = selectedCategoryId,
            let actualAmount = DecimalInputParser.parse(actualAmountText)
        else { return }

        isSaving = true
        errorMessage = nil
        Task {
            defer { isSaving = false }
            do {
                try await store.createCategoryCorrection(
                    categoryId: categoryId,
                    month: store.selectedMonth,
                    actualAmount: actualAmount,
                    personId: personId
                )
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}

// MARK: - History Sheet

struct BudgetItemHistorySheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var store: BudgetStore
    let item: BudgetItemResponse

    @State private var entries: [BudgetItemHistoryEntryResponse] = []
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var linkedDeletion: BudgetItemHistoryEntryResponse?
    @State private var entryPendingDeletion: BudgetItemHistoryEntryResponse?

    private var sortedEntries: [BudgetItemHistoryEntryResponse] {
        entries.sorted { lhs, rhs in
            if lhs.startDate != rhs.startDate {
                return lhs.startDate < rhs.startDate
            }
            if lhs.isSuspension != rhs.isSuspension {
                return !lhs.isSuspension
            }
            return (lhs.id ?? 0) < (rhs.id ?? 0)
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if isLoading && entries.isEmpty {
                    ProgressView("Historie wird geladen…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color(.systemGroupedBackground))
                } else if let errorMessage, entries.isEmpty {
                    ContentUnavailableView {
                        Label("Fehler beim Laden", systemImage: "exclamationmark.triangle")
                    } description: {
                        Text(errorMessage)
                    }
                } else if sortedEntries.isEmpty {
                    ContentUnavailableView("Keine Historie gefunden", systemImage: "clock")
                } else {
                    List {
                        Section("Verlauf") {
                            Chart(sortedEntries, id: \.stableId) { entry in
                                let label = String(entry.startDate.prefix(7))
                                LineMark(
                                    x: .value("Start", label),
                                    y: .value("Betrag", NSDecimalNumber(decimal: entry.amount).doubleValue)
                                )
                                .foregroundStyle(Color.accentColor)
                                PointMark(
                                    x: .value("Start", label),
                                    y: .value("Betrag", NSDecimalNumber(decimal: entry.amount).doubleValue)
                                )
                                .foregroundStyle(entry.isSuspension ? Color.orange : Color.accentColor)
                            }
                            .frame(height: 180)
                            .padding(.vertical, 6)
                        }

                        Section("Einträge") {
                            ForEach(sortedEntries, id: \.stableId) { entry in
                                AmountRow(
                                    title: rangeLabel(for: entry),
                                    subtitle:
                                        "\(entry.isSuspension ? "Ausgesetzt" : entry.frequency.displayLabel) · \(store.personName(for: entry.personId))",
                                    amount: entry.amount,
                                    titleColor: entry.isSuspension ? .orange : nil
                                )
                                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                    if entry.canDelete {
                                        Button(role: .destructive) {
                                            entryPendingDeletion = entry
                                        } label: {
                                            Label("Löschen", systemImage: "trash")
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .listStyle(.insetGrouped)
                }
            }
            .navigationTitle("Historie: \(item.name)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Schließen") { dismiss() }
                }
            }
            .confirmationDialog(
                "Eintrag wirklich löschen?",
                isPresented: Binding(
                    get: { entryPendingDeletion != nil },
                    set: { if !$0 { entryPendingDeletion = nil } }
                ),
                titleVisibility: .visible
            ) {
                Button("Löschen", role: .destructive) {
                    if let target = entryPendingDeletion {
                        Task { await deleteEntry(target) }
                    }
                    entryPendingDeletion = nil
                }
                Button("Abbrechen", role: .cancel) {
                    entryPendingDeletion = nil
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
                    Task { await deleteEntry(target, unassign: true) }
                }
                Button("Abbrechen", role: .cancel) {}
            } message: { _ in
                Text(
                    "Diesem Budgetposten sind Umsätze oder Regeln zugeordnet. Die Umsätze bleiben erhalten. Ihre Zuordnung wird aufgehoben und die zugehörigen Regeln werden auch auf dem Server gelöscht."
                )
            }
            .task {
                await loadHistory()
            }
        }
    }

    private func rangeLabel(for entry: BudgetItemHistoryEntryResponse) -> String {
        let start = String(entry.startDate.prefix(7))
        let end = entry.endDate.map { String($0.prefix(7)) } ?? "offen"
        return "\(start) – \(end)"
    }

    private func loadHistory() async {
        guard let id = item.id else { return }
        isLoading = true
        errorMessage = nil
        do {
            entries = try await store.fetchBudgetItemHistory(id: id)
            isLoading = false
        } catch {
            isLoading = false
            errorMessage = error.localizedDescription
        }
    }

    private func deleteEntry(_ entry: BudgetItemHistoryEntryResponse, unassign: Bool = false) async {
        do {
            if entry.isSuspension, let suspensionId = entry.suspensionId {
                try await store.deleteBudgetItemSuspension(id: suspensionId)
            } else if let id = entry.id {
                try await store.deleteBudgetItem(id: id, unassign: unassign)
            }
            await loadHistory()
        } catch BudgetStore.DeletionConflict.assigned {
            linkedDeletion = entry
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - Due Dates Sheet

struct BudgetItemDueDatesSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var store: BudgetStore
    let item: BudgetItemResponse

    @State private var dueDates: [String] = []
    @State private var isLoading = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Group {
                if isLoading && dueDates.isEmpty {
                    ProgressView("Fälligkeiten werden geladen…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color(.systemGroupedBackground))
                } else if let errorMessage, dueDates.isEmpty {
                    ContentUnavailableView {
                        Label("Fehler beim Laden", systemImage: "exclamationmark.triangle")
                    } description: {
                        Text(errorMessage)
                    }
                } else if dueDates.isEmpty {
                    ContentUnavailableView(
                        "Keine Fälligkeiten",
                        systemImage: "calendar.badge.exclamationmark",
                        description: Text("Keine Fälligkeiten im Jahr \(String(store.selectedYear)).")
                    )
                } else {
                    List {
                        Section("Fälligkeiten \(String(store.selectedYear))") {
                            ForEach(dueDates, id: \.self) { date in
                                Label(
                                    YearMonth(apiString: date)?.displayTitle ?? ISODateHelper.displayDate(date),
                                    systemImage: "calendar"
                                )
                            }
                        }
                    }
                    .listStyle(.insetGrouped)
                }
            }
            .navigationTitle("Fälligkeiten: \(item.name)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Schließen") { dismiss() }
                }
            }
            .task {
                await loadDueDates()
            }
        }
    }

    private func loadDueDates() async {
        guard let id = item.id else { return }
        isLoading = true
        errorMessage = nil
        do {
            let response = try await store.fetchBudgetItemDueDates(id: id, year: store.selectedYear)
            dueDates = response.dueDates
            isLoading = false
        } catch {
            isLoading = false
            errorMessage = error.localizedDescription
        }
    }
}
