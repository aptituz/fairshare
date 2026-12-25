// Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
// SPDX-License-Identifier: GPL-3.0-only

import SwiftUI

@main
struct FairshareApp: App {
    @State private var authStore: AuthStore
    @State private var budgetStore: BudgetStore
    @State private var appearanceStore: AppearanceStore

    init() {
        let serverConfig = ServerConfigurationStore()
        let apiClient = FairshareAPIClient(baseURL: serverConfig.baseURL)
        let authStore = AuthStore(api: apiClient, serverConfig: serverConfig)
        let budgetStore = BudgetStore(
            api: apiClient,
            onUnauthorized: { [weak authStore] in
                await authStore?.handleSessionExpired()
            }
        )
        _authStore = State(initialValue: authStore)
        _budgetStore = State(initialValue: budgetStore)
        _appearanceStore = State(initialValue: AppearanceStore())
    }

    var body: some Scene {
        WindowGroup {
            RootView(
                authStore: authStore,
                budgetStore: budgetStore,
                appearanceStore: appearanceStore
            )
            .preferredColorScheme(appearanceStore.appearance.colorScheme)
        }
    }
}
