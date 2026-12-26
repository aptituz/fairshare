// Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
// SPDX-License-Identifier: GPL-3.0-only

import SwiftUI

struct PersonsView: View {
    @Bindable var store: BudgetStore

    @State private var activeSheet: PersonSheet?

    private enum PersonSheet: Identifiable {
        case create
        case edit(PersonResponse)
        case setPassword(PersonResponse)

        var id: String {
            switch self {
            case .create: return "create"
            case let .edit(person): return "edit-\(person.id ?? 0)"
            case let .setPassword(person): return "pw-\(person.id ?? 0)"
            }
        }
    }

    var body: some View {
        List {
            if store.persons.isEmpty {
                Section {
                    ContentUnavailableView(
                        "Keine Personen",
                        systemImage: "person.2",
                        description: Text("Lege Personen für die Zuordnung von Budgets an.")
                    )
                    .listRowBackground(Color.clear)
                }
            } else {
                Section {
                    ForEach(store.sortedPersons) { person in
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(person.name)
                                    .font(.body.weight(.medium))
                                Text("@\(person.username)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if person.hasPassword {
                                Image(systemName: "lock.fill")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .accessibilityLabel("Passwort gesetzt")
                            }
                            Menu {
                                Button {
                                    activeSheet = .edit(person)
                                } label: {
                                    Label("Bearbeiten", systemImage: "pencil")
                                }
                                Button {
                                    activeSheet = .setPassword(person)
                                } label: {
                                    Label(
                                        person.hasPassword ? "Passwort ändern" : "Passwort setzen",
                                        systemImage: "key"
                                    )
                                }
                            } label: {
                                Image(systemName: "ellipsis.circle")
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .swipeActions(edge: .trailing) {
                            Button {
                                activeSheet = .setPassword(person)
                            } label: {
                                Label("Passwort", systemImage: "key")
                            }
                            .tint(.orange)
                            Button {
                                activeSheet = .edit(person)
                            } label: {
                                Label("Bearbeiten", systemImage: "pencil")
                            }
                            .tint(.blue)
                        }
                    }
                } footer: {
                    Text("Lege Personen für die Zuordnung von Einnahmen, Ausgaben und Sparkonten an.")
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Personen")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    activeSheet = .create
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("Person hinzufügen")
            }
        }
        .refreshable {
            await store.loadReferenceData()
        }
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .create:
                CreatePersonSheet(store: store)
            case let .edit(person):
                EditPersonSheet(store: store, person: person)
            case let .setPassword(person):
                SetPersonPasswordSheet(store: store, person: person)
            }
        }
    }
}

private struct CreatePersonSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var store: BudgetStore

    @State private var name = ""
    @State private var isSaving = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Neue Person") {
                    TextField("Name (z. B. Alex)", text: $name)
                        .submitLabel(.done)
                        .onSubmit(save)
                }

                if let errorMessage {
                    Section {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("Person hinzufügen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Hinzufügen") { save() }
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
        Task {
            defer { isSaving = false }
            do {
                try await store.createPerson(name: trimmed)
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}

private struct EditPersonSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var store: BudgetStore
    let person: PersonResponse

    @State private var name: String
    @State private var username: String
    @State private var isSaving = false
    @State private var errorMessage: String?

    init(store: BudgetStore, person: PersonResponse) {
        self.store = store
        self.person = person
        _name = State(initialValue: person.name)
        _username = State(initialValue: person.username)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Person") {
                    TextField("Name", text: $name)
                    TextField("Benutzername", text: $username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }

                if let errorMessage {
                    Section {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("Person bearbeiten")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Speichern") { save() }
                        .disabled(
                            name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                || username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                || isSaving
                        )
                }
            }
        }
    }

    private func save() {
        guard let id = person.id else { return }
        isSaving = true
        errorMessage = nil
        Task {
            defer { isSaving = false }
            do {
                try await store.updatePerson(id: id, name: name, username: username)
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}

private struct SetPersonPasswordSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var store: BudgetStore
    let person: PersonResponse

    @State private var password = ""
    @State private var confirmPassword = ""
    @State private var isSaving = false
    @State private var errorMessage: String?

    private var mismatch: Bool {
        !confirmPassword.isEmpty && password != confirmPassword
    }

    private var canSave: Bool {
        !password.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && password == confirmPassword
            && !isSaving
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    SecureField("Neues Passwort", text: $password)
                        .textContentType(.newPassword)
                    SecureField("Passwort bestätigen", text: $confirmPassword)
                        .textContentType(.newPassword)
                } header: {
                    Text("Person: \(person.name)")
                } footer: {
                    if mismatch {
                        Text("Passwörter stimmen nicht überein.")
                            .foregroundStyle(.red)
                    }
                }

                if let errorMessage {
                    Section {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle(person.hasPassword ? "Passwort ändern" : "Passwort setzen")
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
        }
    }

    private func save() {
        guard let id = person.id, canSave else { return }
        isSaving = true
        errorMessage = nil
        Task {
            defer { isSaving = false }
            do {
                try await store.setPersonPassword(id: id, newPassword: password)
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}
