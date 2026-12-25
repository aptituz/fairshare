// Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
// SPDX-License-Identifier: GPL-3.0-only

import SwiftUI

struct RootView: View {
    @Bindable var authStore: AuthStore
    @Bindable var budgetStore: BudgetStore
    @Bindable var appearanceStore: AppearanceStore

    var body: some View {
        Group {
            switch authStore.phase {
            case .checkingSession:
                checkingSessionView
            case .unauthenticated:
                AuthView(authStore: authStore)
            case .authenticated:
                MainNavigationView(
                    authStore: authStore,
                    budgetStore: budgetStore,
                    appearanceStore: appearanceStore
                )
            }
        }
        .animation(.default, value: authStore.isAuthenticated)
        .task {
            await authStore.bootstrap()
        }
        .onChange(of: authStore.isAuthenticated) { _, isAuthenticated in
            if !isAuthenticated {
                budgetStore.reset()
            }
        }
    }

    private var checkingSessionView: some View {
        VStack(spacing: 20) {
            Image("FairshareLogo")
                .resizable()
                .scaledToFit()
                .frame(maxHeight: 64)
                .accessibilityHidden(true)

            ProgressView("Sitzung wird geprüft…")
                .foregroundStyle(.secondary)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemGroupedBackground))
    }
}
