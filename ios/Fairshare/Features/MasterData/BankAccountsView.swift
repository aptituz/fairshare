// Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
// SPDX-License-Identifier: GPL-3.0-only

import SwiftUI

struct BankAccountsView: View {
    @Bindable var store: BudgetStore

    @State private var activeSheet: AccountSheet?
    @State private var accountPendingDeletion: BankAccountResponse?
    @State private var errorMessage: String?

    private enum AccountSheet: Identifiable {
        case create
        case edit(BankAccountResponse)

        var id: String {
            switch self {
            case .create: return "create"
            case let .edit(account): return "edit-\(account.id ?? 0)"
            }
        }
    }

    var body: some View {
        List {
            if let errorMessage {
                Section {
                    Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                }
            }

            if store.bankAccounts.isEmpty {
                Section {
                    ContentUnavailableView(
                        "Keine Bankkonten",
                        systemImage: "building.columns",
                        description: Text("Pflege Bankkonten, IBANs und ordne sie Personen zu.")
                    )
                    .listRowBackground(Color.clear)
                }
            } else {
                Section {
                    ForEach(store.bankAccounts) { account in
                        Button {
                            activeSheet = .edit(account)
                        } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                HStack {
                                    Text(account.name)
                                        .font(.body.weight(.medium))
                                        .foregroundStyle(.primary)
                                    Spacer()
                                    Text(store.personName(for: account.ownerId))
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }
                                if let iban = account.formattedIBAN {
                                    Text(iban)
                                        .font(.caption.monospaced())
                                        .foregroundStyle(.secondary)
                                }
                                if account.startDate != nil || account.endDate != nil {
                                    Text(validityLabel(for: account))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .padding(.vertical, 2)
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button(role: .destructive) {
                                accountPendingDeletion = account
                            } label: {
                                Label("Löschen", systemImage: "trash")
                            }
                            Button {
                                activeSheet = .edit(account)
                            } label: {
                                Label("Bearbeiten", systemImage: "pencil")
                            }
                            .tint(.blue)
                        }
                    }
                } footer: {
                    Text("Pflege Bankkonten und ordne sie Personen zu.")
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Bankkonten")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    activeSheet = .create
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("Bankkonto hinzufügen")
            }
        }
        .refreshable {
            await store.loadReferenceData()
        }
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .create:
                BankAccountFormSheet(store: store, editingAccount: nil)
            case let .edit(account):
                BankAccountFormSheet(store: store, editingAccount: account)
            }
        }
        .confirmationDialog(
            "Bankkonto wirklich löschen?",
            isPresented: Binding(
                get: { accountPendingDeletion != nil },
                set: { if !$0 { accountPendingDeletion = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Löschen", role: .destructive) {
                if let target = accountPendingDeletion, let id = target.id {
                    Task { await deleteAccount(id: id) }
                }
                accountPendingDeletion = nil
            }
            Button("Abbrechen", role: .cancel) {
                accountPendingDeletion = nil
            }
        }
    }

    private func validityLabel(for account: BankAccountResponse) -> String {
        let start = account.startDate.map { ISODateHelper.displayDate($0) } ?? "offen"
        let end = account.endDate.map { ISODateHelper.displayDate($0) } ?? "offen"
        return "Gültig: \(start) – \(end)"
    }

    private func deleteAccount(id: Int64) async {
        errorMessage = nil
        do {
            try await store.deleteBankAccount(id: id)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private struct BankAccountFormSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var store: BudgetStore
    let editingAccount: BankAccountResponse?

    @State private var name: String
    @State private var ownerId: Int64?
    @State private var iban: String
    @State private var startDate: Date
    @State private var hasEndDate: Bool
    @State private var endDate: Date
    @State private var isSaving = false
    @State private var errorMessage: String?

    init(store: BudgetStore, editingAccount: BankAccountResponse?) {
        self.store = store
        self.editingAccount = editingAccount

        let defaultStart =
            ISODateHelper.date(from: editingAccount?.startDate)
            ?? ISODateHelper.date(from: ISODateHelper.monthStartISOString(for: store.selectedMonth))
            ?? Date()
        let existingEnd = ISODateHelper.date(from: editingAccount?.endDate)

        _name = State(initialValue: editingAccount?.name ?? "")
        _ownerId = State(initialValue: editingAccount?.ownerId)
        _iban = State(initialValue: editingAccount?.formattedIBAN ?? editingAccount?.iban ?? "")
        _startDate = State(initialValue: defaultStart)
        _hasEndDate = State(initialValue: existingEnd != nil)
        _endDate = State(initialValue: existingEnd ?? defaultStart)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Bankkonto") {
                    TextField("Name (z. B. Girokonto)", text: $name)

                    Picker("Inhaber", selection: $ownerId) {
                        Text("Gemeinsam").tag(Optional<Int64>.none)
                        ForEach(store.sortedPersons) { person in
                            if let id = person.id {
                                Text(person.name).tag(Optional(id))
                            }
                        }
                    }

                    if store.supportsBankAccounts {
                        TextField("IBAN (optional)", text: $iban)
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled()
                    }
                }

                Section("Gültigkeit") {
                    DatePicker("Startdatum", selection: $startDate, displayedComponents: .date)
                    Toggle("Enddatum festlegen", isOn: $hasEndDate)
                    if hasEndDate {
                        DatePicker("Enddatum", selection: $endDate, displayedComponents: .date)
                    }
                }

                if let errorMessage {
                    Section {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle(editingAccount == nil ? "Neues Bankkonto" : "Bankkonto bearbeiten")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Speichern") { save() }
                        .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isSaving)
                }
            }
        }
    }

    private func save() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        isSaving = true
        errorMessage = nil

        let startISO = ISODateHelper.isoString(from: startDate)
        let endISO = hasEndDate ? ISODateHelper.isoString(from: endDate) : nil

        Task {
            defer { isSaving = false }
            do {
                if let id = editingAccount?.id {
                    try await store.updateBankAccount(
                        id: id,
                        name: trimmed,
                        ownerId: ownerId,
                        startDate: startISO,
                        endDate: endISO,
                        iban: store.supportsBankAccounts ? iban : nil
                    )
                } else {
                    try await store.createBankAccount(
                        name: trimmed,
                        ownerId: ownerId,
                        startDate: startISO,
                        endDate: endISO,
                        iban: store.supportsBankAccounts ? iban : nil
                    )
                }
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}
