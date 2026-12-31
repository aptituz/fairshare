// Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
// SPDX-License-Identifier: GPL-3.0-only

import SwiftUI

struct MainNavigationView: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @Bindable var authStore: AuthStore
    @Bindable var budgetStore: BudgetStore
    @Bindable var appearanceStore: AppearanceStore
    @Bindable var appLockStore: AppLockStore

    @State private var selectedTab: CompactTab = .overview
    @State private var sidebarSelection: SidebarDestination? = .overview
    @State private var isAccountSheetPresented = false

    var body: some View {
        Group {
            if horizontalSizeClass == .regular {
                splitNavigation
            } else {
                tabNavigation
            }
        }
        .sheet(isPresented: $isAccountSheetPresented) {
            AccountSheetView(
                authStore: authStore,
                appearanceStore: appearanceStore,
                appLockStore: appLockStore
            )
            .preferredColorScheme(appearanceStore.appearance.colorScheme)
        }
        .task {
            if budgetStore.summary == nil {
                await budgetStore.loadAll()
            }
        }
    }

    private var tabNavigation: some View {
        TabView(selection: $selectedTab) {
            NavigationStack {
                OverviewView(store: budgetStore, username: authStore.currentUser?.username, onOpenAccount: openAccount)
            }
            .tabItem {
                Label(CompactTab.overview.tabTitle, systemImage: CompactTab.overview.systemImage)
            }
            .tag(CompactTab.overview)

            NavigationStack {
                CostSharingView(store: budgetStore, onOpenAccount: openAccount)
            }
            .tabItem {
                Label(CompactTab.costSharing.tabTitle, systemImage: CompactTab.costSharing.systemImage)
            }
            .tag(CompactTab.costSharing)

            NavigationStack {
                DataEntryView(store: budgetStore, onOpenAccount: openAccount)
            }
            .tabItem {
                Label(CompactTab.dataEntry.tabTitle, systemImage: CompactTab.dataEntry.systemImage)
            }
            .tag(CompactTab.dataEntry)

            NavigationStack {
                WealthView(store: budgetStore, onOpenAccount: openAccount)
            }
            .tabItem {
                Label(CompactTab.wealth.tabTitle, systemImage: CompactTab.wealth.systemImage)
            }
            .tag(CompactTab.wealth)

            NavigationStack {
                MoreView(
                    authStore: authStore,
                    budgetStore: budgetStore,
                    appearanceStore: appearanceStore,
                    onOpenAccount: openAccount
                )
            }
            .tabItem {
                Label(CompactTab.more.tabTitle, systemImage: CompactTab.more.systemImage)
            }
            .tag(CompactTab.more)
        }
    }

    private var splitNavigation: some View {
        NavigationSplitView {
            List(selection: $sidebarSelection) {
                Section("Auswertung") {
                    sidebarRow(.overview)
                    sidebarRow(.yearlyOverview)
                    sidebarRow(.wealth)
                    sidebarRow(.costSharing)
                }
                Section("Datenerfassung") {
                    sidebarRow(.dataEntry)
                    sidebarRow(.transactions)
                }
                Section("Stammdaten") {
                    sidebarRow(.categories)
                    sidebarRow(.persons)
                    sidebarRow(.bankAccounts)
                    sidebarRow(.dataTransfer)
                }
            }
            .listStyle(.sidebar)
            .navigationTitle("Fairshare")
            .toolbar {
                ToolbarItem(placement: .bottomBar) {
                    if let user = authStore.currentUser {
                        Button(action: openAccount) {
                            HStack(spacing: 8) {
                                Image(systemName: "person.crop.circle")
                                Text(user.displayName)
                                    .lineLimit(1)
                            }
                        }
                    }
                }
            }
        } detail: {
            NavigationStack {
                sidebarDestinationView(for: sidebarSelection ?? .overview)
            }
        }
    }

    private func sidebarRow(_ destination: SidebarDestination) -> some View {
        Label(destination.title, systemImage: destination.systemImage)
            .tag(destination)
    }

    @ViewBuilder
    private func sidebarDestinationView(for destination: SidebarDestination) -> some View {
        switch destination {
        case .overview:
            OverviewView(store: budgetStore, username: authStore.currentUser?.username, onOpenAccount: openAccount)
        case .yearlyOverview:
            YearlyOverviewView(store: budgetStore, onOpenAccount: openAccount)
        case .wealth:
            WealthView(store: budgetStore, onOpenAccount: openAccount)
        case .costSharing:
            CostSharingView(store: budgetStore, onOpenAccount: openAccount)
        case .dataEntry:
            DataEntryView(store: budgetStore, onOpenAccount: openAccount)
        case .categories:
            CategoriesView(store: budgetStore)
        case .persons:
            PersonsView(store: budgetStore)
        case .bankAccounts:
            BankAccountsView(store: budgetStore)
        case .transactions:
            DKBImportView(auth: authStore, store: budgetStore)
        case .dataTransfer:
            DataTransferView(auth: authStore, store: budgetStore)
        }
    }

    private func openAccount() {
        isAccountSheetPresented = true
    }
}
