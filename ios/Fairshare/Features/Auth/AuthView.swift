// Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
// SPDX-License-Identifier: GPL-3.0-only

import SwiftUI

struct AuthView: View {
    @Bindable var authStore: AuthStore

    @State private var username = ""
    @State private var password = ""
    @State private var isServerSettingsPresented = false
    @FocusState private var focusedField: Field?

    private enum Field: Hashable {
        case username
        case password
    }

    private var canSubmit: Bool {
        !username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !password.isEmpty
            && !authStore.isSubmitting
    }

    var body: some View {
        NavigationStack {
            Form {
                headerSection
                errorSection
                credentialsSection
                submitSection
                serverSection
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        isServerSettingsPresented = true
                    } label: {
                        Image(systemName: "server.rack")
                    }
                    .accessibilityLabel("Server-Einstellungen")
                }
            }
            .sheet(isPresented: $isServerSettingsPresented) {
                ServerSettingsSheet(authStore: authStore)
            }
        }
    }

    private var headerSection: some View {
        Section {
            VStack(spacing: 12) {
                Image("FairshareLogo")
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: 64)
                    .accessibilityHidden(true)

                Text(authStore.setupRequired ? "Ersteinrichtung" : "Anmeldung")
                    .font(.title2.bold())
                    .multilineTextAlignment(.center)

                Text(
                    authStore.setupRequired
                        ? "Setze das erste Passwort für eine bestehende Person."
                        : "Melde dich an, um deine gemeinsame Kostenverteilung einzusehen."
                )
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .listRowBackground(Color.clear)
        }
    }

    @ViewBuilder
    private var errorSection: some View {
        if let errorMessage = authStore.errorMessage {
            Section {
                Label {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(errorMessage)
                            .font(.subheadline)
                        if !authStore.statusLoaded {
                            Button("Verbindung erneut prüfen") {
                                Task {
                                    await authStore.refreshAuthStatus()
                                }
                            }
                            .font(.subheadline.weight(.medium))
                        }
                    }
                } icon: {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                }
                .foregroundStyle(.primary)
            }
        }
    }

    private var credentialsSection: some View {
        Section("Zugangsdaten") {
            HStack(spacing: 12) {
                Image(systemName: "person")
                    .foregroundStyle(.secondary)
                    .frame(width: 20)
                TextField("Benutzername", text: $username)
                    .textContentType(.username)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.next)
                    .focused($focusedField, equals: .username)
                    .onSubmit {
                        focusedField = .password
                    }
            }

            HStack(spacing: 12) {
                Image(systemName: "lock")
                    .foregroundStyle(.secondary)
                    .frame(width: 20)
                SecureField("Passwort", text: $password)
                    .textContentType(authStore.setupRequired ? .newPassword : .password)
                    .submitLabel(.go)
                    .focused($focusedField, equals: .password)
                    .onSubmit {
                        submit()
                    }
            }
        }
    }

    private var submitSection: some View {
        Section {
            Button(action: submit) {
                HStack(spacing: 8) {
                    if authStore.isSubmitting {
                        ProgressView()
                            .tint(.white)
                    }
                    Text(authStore.setupRequired ? "Passwort setzen" : "Anmelden")
                        .fontWeight(.semibold)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
            }
            .buttonStyle(.borderedProminent)
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
            .disabled(!canSubmit)
        }
    }

    private var serverSection: some View {
        Section("Server") {
            Button {
                isServerSettingsPresented = true
            } label: {
                LabeledContent("Adresse") {
                    Text(authStore.serverConfig.baseURLString)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            .foregroundStyle(.primary)
        }
    }

    private func submit() {
        guard canSubmit else { return }
        focusedField = nil
        let submittedUsername = username
        let submittedPassword = password
        Task {
            let success = await authStore.submitCredentials(
                username: submittedUsername,
                password: submittedPassword
            )
            if success {
                username = ""
                password = ""
            }
        }
    }
}
