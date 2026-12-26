// Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
// SPDX-License-Identifier: GPL-3.0-only

import SwiftUI

struct RootView: View {
    @Environment(\.scenePhase) private var scenePhase

    @Bindable var authStore: AuthStore
    @Bindable var budgetStore: BudgetStore
    @Bindable var appearanceStore: AppearanceStore
    @Bindable var appLockStore: AppLockStore

    @State private var hasOpenedSession = false

    private var shouldShowPrivacyCover: Bool {
        authStore.isAuthenticated
            && !appLockStore.isLocked
            && !appLockStore.isAuthenticating
            && scenePhase != .active
    }

    var body: some View {
        Group {
            switch authStore.phase {
            case .checkingSession:
                checkingSessionView
            case .unauthenticated:
                AuthView(authStore: authStore)
            case .authenticated:
                if hasOpenedSession || !appLockStore.isLocked {
                    MainNavigationView(
                        authStore: authStore,
                        budgetStore: budgetStore,
                        appearanceStore: appearanceStore,
                        appLockStore: appLockStore
                    )
                    .onAppear { hasOpenedSession = true }
                } else {
                    privacyCoverView
                }
            }
        }
        .background {
            SecurityWindow(
                visible: authStore.isAuthenticated && (appLockStore.isLocked || shouldShowPrivacyCover)
            ) {
                Group {
                    if appLockStore.isLocked {
                        AppLockOverlayView(appLockStore: appLockStore, authStore: authStore)
                    } else {
                        privacyCoverView
                    }
                }
                .environment(\.scenePhase, scenePhase)
                .preferredColorScheme(appearanceStore.appearance.colorScheme)
            }
        }
        .task {
            await authStore.bootstrap()
        }
        .onChange(of: authStore.isAuthenticated) { _, isAuthenticated in
            if !isAuthenticated {
                hasOpenedSession = false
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

// A separate window covers presented sheets without dismissing their editors.
struct SecurityWindow<Content: View>: UIViewRepresentable {
    let visible: Bool
    @ViewBuilder let content: () -> Content

    func makeUIView(context: Context) -> Anchor {
        Anchor()
    }

    func updateUIView(_ anchor: Anchor, context: Context) {
        anchor.cover = visible ? content() : nil
    }

    final class Anchor: UIView {
        private var shield: UIWindow?
        var cover: Content? {
            didSet { updateShield() }
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            updateShield()
        }

        private func updateShield() {
            guard let scene = window?.windowScene, let cover else {
                let restoreFocus = shield?.isKeyWindow == true
                shield?.isHidden = true
                if restoreFocus { window?.makeKey() }
                shield = nil
                return
            }
            if let host = shield?.rootViewController as? UIHostingController<Content> {
                host.rootView = cover
                return
            }
            let shield = UIWindow(windowScene: scene)
            shield.windowLevel = .alert + 1
            shield.rootViewController = UIHostingController(rootView: cover)
            self.shield = shield
            shield.makeKeyAndVisible()
        }
    }
}
