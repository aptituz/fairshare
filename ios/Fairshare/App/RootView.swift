// Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
// SPDX-License-Identifier: GPL-3.0-only

import SwiftUI

struct RootView: View {
    @Environment(\.scenePhase) private var scenePhase

    @Bindable var authStore: AuthStore
    @Bindable var budgetStore: BudgetStore
    @Bindable var appearanceStore: AppearanceStore
    @Bindable var appLockStore: AppLockStore

    private var shouldShowPrivacyCover: Bool {
        authStore.isAuthenticated
            && !appLockStore.isLocked
            && !appLockStore.isAuthenticating
            && scenePhase != .active
    }

    var body: some View {
        ZStack {
            Group {
                switch authStore.phase {
                case .checkingSession:
                    checkingSessionView
                case .unauthenticated:
                    AuthView(authStore: authStore)
                case .authenticated:
                    if appLockStore.isLocked {
                        AppLockOverlayView(
                            appLockStore: appLockStore,
                            authStore: authStore
                        )
                    } else {
                        MainNavigationView(
                            authStore: authStore,
                            budgetStore: budgetStore,
                            appearanceStore: appearanceStore,
                            appLockStore: appLockStore
                        )
                    }
                }
            }

            if shouldShowPrivacyCover {
                privacyCoverView
                    .transition(.opacity)
            }
        }
        .animation(.default, value: authStore.isAuthenticated)
        .animation(.easeInOut(duration: 0.2), value: appLockStore.isLocked)
        .task {
            await authStore.bootstrap()
        }
        .onChange(of: authStore.isAuthenticated) { _, isAuthenticated in
            if !isAuthenticated {
                budgetStore.reset()
            }
            appLockStore.handleAuthStateChanged(isAuthenticated: isAuthenticated)
        }
        .onChange(of: scenePhase) { _, newPhase in
            appLockStore.handleScenePhaseChange(
                newPhase,
                isAuthenticated: authStore.isAuthenticated
            )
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

    private var privacyCoverView: some View {
        VStack(spacing: 16) {
            Image("FairshareLogo")
                .resizable()
                .scaledToFit()
                .frame(maxHeight: 64)
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemGroupedBackground))
        .ignoresSafeArea()
    }
}
