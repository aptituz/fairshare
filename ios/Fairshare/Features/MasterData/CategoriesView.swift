// Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
// SPDX-License-Identifier: GPL-3.0-only

import SwiftUI

struct CategoriesView: View {
    @Bindable var store: BudgetStore

    @State private var activeSheet: CategorySheet?
    @State private var categoryPendingDeletion: CategoryResponse?
    @State private var errorMessage: String?

    private enum CategorySheet: Identifiable {
        case create(BudgetItemType)
        case edit(CategoryResponse)

        var id: String {
            switch self {
            case let .create(type): return "create-\(type.rawValue)"
            case let .edit(cat): return "edit-\(cat.id ?? 0)"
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

            categorySection(
                title: "Einnahmen",
                categories: store.incomeCategories,
                emptyText: "Keine Einnahmen-Kategorien vorhanden."
            )

            categorySection(
                title: "Ausgaben",
                categories: store.expenseCategories,
                emptyText: "Keine Ausgaben-Kategorien vorhanden."
            )
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Kategorien")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        activeSheet = .create(.income)
                    } label: {
                        Label("Einnahmen-Kategorie", systemImage: "arrow.down.left.circle")
                    }
                    Button {
                        activeSheet = .create(.expense)
                    } label: {
                        Label("Ausgaben-Kategorie", systemImage: "arrow.up.right.circle")
                    }
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("Kategorie hinzufügen")
            }
        }
        .refreshable {
            await store.loadReferenceData()
        }
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case let .create(type):
                CategoryFormSheet(store: store, mode: .create(type))
            case let .edit(category):
                CategoryFormSheet(store: store, mode: .edit(category))
            }
        }
        .confirmationDialog(
            "Kategorie wirklich löschen?",
            isPresented: Binding(
                get: { categoryPendingDeletion != nil },
                set: { if !$0 { categoryPendingDeletion = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Löschen", role: .destructive) {
                if let target = categoryPendingDeletion, let id = target.id {
                    Task { await deleteCategory(id: id) }
                }
                categoryPendingDeletion = nil
            }
            Button("Abbrechen", role: .cancel) {
                categoryPendingDeletion = nil
            }
        }
    }

    private func categorySection(
        title: String,
        categories: [CategoryResponse],
        emptyText: String
    ) -> some View {
        Section(title) {
            if categories.isEmpty {
                Text(emptyText)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(categories) { category in
                    Button {
                        activeSheet = .edit(category)
                    } label: {
                        HStack {
                            Text(category.name)
                                .foregroundStyle(.primary)
                            Spacer()
                            if let id = category.id {
                                Text("#\(id)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                            }
                        }
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button(role: .destructive) {
                            categoryPendingDeletion = category
                        } label: {
                            Label("Löschen", systemImage: "trash")
                        }
                        Button {
                            activeSheet = .edit(category)
                        } label: {
                            Label("Umbenennen", systemImage: "pencil")
                        }
                        .tint(.blue)
                    }
                }
            }
        }
    }

    private func deleteCategory(id: Int64) async {
        errorMessage = nil
        do {
            try await store.deleteCategory(id: id)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private struct CategoryFormSheet: View {
    enum Mode {
        case create(BudgetItemType)
        case edit(CategoryResponse)
    }

    @Environment(\.dismiss) private var dismiss
    @Bindable var store: BudgetStore
    let mode: Mode

    @State private var name: String
    @State private var isSaving = false
    @State private var errorMessage: String?

    init(store: BudgetStore, mode: Mode) {
        self.store = store
        self.mode = mode
        switch mode {
        case .create:
            _name = State(initialValue: "")
        case let .edit(category):
            _name = State(initialValue: category.name)
        }
    }

    private var title: String {
        switch mode {
        case let .create(type):
            return type == .income ? "Neue Einnahmen-Kategorie" : "Neue Ausgaben-Kategorie"
        case .edit:
            return "Kategorie umbenennen"
        }
    }

    private var placeholder: String {
        switch mode {
        case let .create(type):
            return type == .income ? "z. B. Gehalt" : "z. B. Miete"
        case .edit:
            return "Name"
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Name") {
                    TextField(placeholder, text: $name)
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
            .navigationTitle(title)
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
        Task {
            defer { isSaving = false }
            do {
                switch mode {
                case let .create(type):
                    _ = try await store.createCategory(type: type, name: trimmed)
                case let .edit(category):
                    if let id = category.id {
                        try await store.updateCategory(id: id, name: trimmed)
                    }
                }
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}
