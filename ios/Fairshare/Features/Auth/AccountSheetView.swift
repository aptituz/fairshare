// Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
// SPDX-License-Identifier: GPL-3.0-only

import SwiftUI

struct AccountSheetView: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var authStore: AuthStore
    @Bindable var appearanceStore: AppearanceStore
    @Bindable var appLockStore: AppLockStore

    @State private var showLogoutConfirmation = false
    @State private var passwordChangedNotice = false

    var body: some View {
        NavigationStack {
            Form {
                if let user = authStore.currentUser {
                    Section("Angemeldet als") {
                        HStack(spacing: 14) {
                            Image(systemName: "person.crop.circle.fill")
                                .font(.system(size: 40))
                                .foregroundStyle(.tint)
                                .accessibilityHidden(true)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(user.displayName)
                                    .font(.headline)
                                Text(user.username)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }

                if passwordChangedNotice {
                    Section {
                        Label("Passwort wurde erfolgreich geändert.", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    }
                }

                Section {
                    NavigationLink {
                        ChangePasswordView(authStore: authStore) {
                            passwordChangedNotice = true
                        }
                    } label: {
                        Label("Passwort ändern", systemImage: "key")
                    }

                    Toggle(
                        isOn: Binding(
                            get: { appLockStore.isEnabled },
                            set: { newValue in
                                Task {
                                    await appLockStore.setEnabled(newValue)
                                }
                            }
                        )
                    ) {
                        Label(
                            appLockStore.capabilities.biometryKind.lockOptionLabel,
                            systemImage: appLockStore.capabilities.biometryKind.systemImage
                        )
                    }
                    .disabled(appLockStore.isAuthenticating || (!appLockStore.isEnabled && !appLockStore.capabilities.isAvailable))

                    if appLockStore.isEnabled {
                        Picker("Automatisch sperren", selection: $appLockStore.timeout) {
                            ForEach(AppLockTimeout.allCases) { option in
                                Text(option.title).tag(option)
                            }
                        }
                    }
                } header: {
                    Text("Sicherheit")
                } footer: {
                    if let lockError = appLockStore.errorMessage {
                        Text(lockError)
                            .foregroundStyle(.red)
                    } else if !appLockStore.capabilities.isAvailable {
                        Text("Richte Face ID, Touch ID oder einen Gerätecode in den iOS-Einstellungen ein, um die App-Sperre zu nutzen.")
                    } else {
                        Text("Schützt deine Finanzdaten beim Öffnen der App mit \(appLockStore.capabilities.biometryKind.lockOptionLabel).")
                    }
                }

                Section("Darstellung") {
                    Picker("Erscheinungsbild", selection: $appearanceStore.appearance) {
                        ForEach(AppAppearance.allCases) { option in
                            Text(option.title).tag(option)
                        }
                    }
                }

                Section("Verbindung") {
                    LabeledContent("Server") {
                        Text(authStore.serverConfig.baseURLString)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }

                Section {
                    Button(role: .destructive) {
                        showLogoutConfirmation = true
                    } label: {
                        Label("Abmelden", systemImage: "rectangle.portrait.and.arrow.right")
                    }
                }
            }
            .navigationTitle("Konto")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                appLockStore.refreshCapabilities()
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") {
                        dismiss()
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
                        dismiss()
                    }
                }
                Button("Abbrechen", role: .cancel) {}
            }
        }
    }
}
