// Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
// SPDX-License-Identifier: GPL-3.0-only

import SwiftUI

struct AppLockOverlayView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Bindable var appLockStore: AppLockStore
    @Bindable var authStore: AuthStore

    @State private var hasAttemptedAutoUnlock = false
    @State private var showLogoutConfirmation = false

    var body: some View {
        VStack(spacing: 24) {
            Spacer()

            Image("FairshareLogo")
                .resizable()
                .scaledToFit()
                .frame(maxHeight: 60)
                .accessibilityHidden(true)

            VStack(spacing: 8) {
                Image(systemName: appLockStore.capabilities.biometryKind.systemImage)
                    .font(.system(size: 36))
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)

                Text("Fairshare ist gesperrt")
                    .font(.title2.bold())
                    .multilineTextAlignment(.center)

                Text("Entsperre die App mit \(appLockStore.capabilities.biometryKind.lockOptionLabel), um fortzufahren.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
            }

            if let errorMessage = appLockStore.errorMessage {
                Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                    .font(.subheadline)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
            }

            Button {
                Task {
                    await appLockStore.unlock()
                }
            } label: {
                HStack(spacing: 8) {
                    if appLockStore.isAuthenticating {
                        ProgressView()
                            .tint(.white)
                    } else {
                        Image(systemName: appLockStore.capabilities.biometryKind.systemImage)
                    }
                    Text("Mit \(appLockStore.capabilities.biometryKind.displayName) entsperren")
                        .fontWeight(.semibold)
                }
                .frame(maxWidth: 280)
                .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .disabled(appLockStore.isAuthenticating)

            Spacer()

            Button("Abmelden", role: .destructive) {
                showLogoutConfirmation = true
            }
            .font(.subheadline)
            .disabled(appLockStore.isAuthenticating)
            .padding(.bottom, 16)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemGroupedBackground))
        .task {
            await attemptAutoUnlockIfActive()
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .background {
                hasAttemptedAutoUnlock = false
            } else if newPhase == .active {
                Task {
                    await attemptAutoUnlockIfActive()
                }
            }
        }
        .confirmationDialog(
            "Wirklich abmelden?",
            isPresented: $showLogoutConfirmation,
            titleVisibility: .visible
        ) {
            Button("Abmelden", role: .destructive) {
                Task {
                    await authStore.logout()
                }
            }
            Button("Abbrechen", role: .cancel) {}
        }
    }

    private func attemptAutoUnlockIfActive() async {
        guard scenePhase == .active, !hasAttemptedAutoUnlock else {
            return
        }
        hasAttemptedAutoUnlock = true
        await appLockStore.unlock()
    }
}
