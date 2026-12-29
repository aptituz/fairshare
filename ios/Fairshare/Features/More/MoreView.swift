// Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
// SPDX-License-Identifier: GPL-3.0-only

import SwiftUI

struct MoreView: View {
    @Bindable var authStore: AuthStore
    @Bindable var budgetStore: BudgetStore
    @Bindable var appearanceStore: AppearanceStore
    let onOpenAccount: () -> Void

    var body: some View {
        List {
            Section("Auswertung") {
                NavigationLink {
                    DKBImportView(auth: authStore, store: budgetStore)
                } label: {
                    Label("Umsätze", systemImage: "list.bullet.rectangle")
                }
                NavigationLink {
                    YearlyOverviewView(store: budgetStore, onOpenAccount: onOpenAccount)
                } label: {
                    Label("Jahresübersicht", systemImage: "chart.bar")
                }
            }

            Section("Stammdaten") {
                NavigationLink {
                    CategoriesView(store: budgetStore)
                } label: {
                    Label("Kategorien", systemImage: "tag")
                }

                NavigationLink {
                    PersonsView(store: budgetStore)
                } label: {
                    Label("Personen", systemImage: "person.3")
                }

                NavigationLink {
                    BankAccountsView(store: budgetStore)
                } label: {
                    Label("Bankkonten", systemImage: "building.columns")
                }

                NavigationLink {
                    DataTransferView(auth: authStore, store: budgetStore)
                } label: {
                    Label("Import / Export", systemImage: "arrow.up.arrow.down.circle")
                }
            }

            Section("Darstellung") {
                Picker("Erscheinungsbild", selection: $appearanceStore.appearance) {
                    ForEach(AppAppearance.allCases) { option in
                        Text(option.title).tag(option)
                    }
                }
            }

            Section("Konto") {
                Button(action: onOpenAccount) {
                    HStack(spacing: 12) {
                        Image(systemName: "person.crop.circle.fill")
                            .font(.title2)
                            .foregroundStyle(.tint)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(authStore.currentUser?.displayName ?? "Konto")
                                .font(.body.weight(.medium))
                                .foregroundStyle(.primary)
                            Text(authStore.serverConfig.baseURLString)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Mehr")
    }
}
