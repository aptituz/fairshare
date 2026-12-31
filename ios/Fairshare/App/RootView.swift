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

    @State private var showSharedImport = false

    @State private var documentURL: URL?
    @State private var importError: String?
    @State private var openingDocument = false

    private var importScope: String? {
        authStore.currentUser.map {
            StatementInbox.scope(server: authStore.serverConfig.baseURLString, username: $0.username)
        }
    }

    private func checkInbox() {
        guard scenePhase == .active, !appLockStore.isLocked, let scope = importScope else { return }
        if (try? StatementInbox.pending(scope)) != nil {
            showSharedImport = true
            return
        }
        guard let url = documentURL, !openingDocument else { return }
        documentURL = nil
        openingDocument = true
        Task {
            defer { openingDocument = false }
            do {
                let statement = try await Task.detached { try DKBStatement.read(url) }.value
                guard scope == importScope else { return }
                try StatementInbox.submit(statement, scope: scope)
                if scenePhase == .active && !appLockStore.isLocked { showSharedImport = true }
            } catch { importError = error.localizedDescription }
        }
    }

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
                    .sheet(isPresented: $showSharedImport) {
                        NavigationStack {
                            DKBImportView(auth: authStore, store: budgetStore, sharedSheet: true)
                                .toolbar {
                                    Button("Schließen") { showSharedImport = false }
                                }
                        }
                    }
                } else {
                    privacyCoverView
                }
            }
        }
        .onOpenURL { url in
            guard url.isFileURL else { return }
            guard documentURL == nil, !openingDocument else {
                importError = "Bitte den aktuellen Import zuerst abschließen."
                return
            }
            documentURL = url
            checkInbox()
        }
        .onChange(of: showSharedImport) { _, visible in
            if !visible, documentURL != nil {
                if let scope = importScope, (try? StatementInbox.pending(scope)) != nil {
                    documentURL = nil
                    importError = StatementInbox.Failure.pending.localizedDescription
                } else {
                    checkInbox()
                }
            }
        }
        .alert(
            "Umsätze",
            isPresented: Binding(
                get: { importError != nil }, set: { if !$0 { importError = nil } }
            )
        ) {
            Button("OK") { importError = nil }
        } message: {
            Text(importError ?? "")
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
        .onChange(of: importScope, initial: true) { _, scope in
            budgetStore.statementScope = scope
            guard authStore.phase != .checkingSession else { return }
            try? StatementInbox.activate(scope)
            if scope == nil { showSharedImport = false }
            checkInbox()
        }
        .onChange(of: appLockStore.isLocked) { _, _ in checkInbox() }
        .onChange(of: authStore.isAuthenticated) { _, isAuthenticated in
            if !isAuthenticated {
                hasOpenedSession = false
                budgetStore.reset()
            }
            appLockStore.handleAuthStateChanged(isAuthenticated: isAuthenticated)
        }
        .onChange(of: scenePhase) { _, newPhase in
            defer { checkInbox() }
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
