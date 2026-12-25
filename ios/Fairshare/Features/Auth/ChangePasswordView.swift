// Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
// SPDX-License-Identifier: GPL-3.0-only

import SwiftUI

struct ChangePasswordView: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var authStore: AuthStore
    let onSuccess: () -> Void

    @State private var currentPassword = ""
    @State private var newPassword = ""
    @State private var confirmPassword = ""
    @State private var isSaving = false
    @State private var errorMessage: String?

    private var passwordsMismatch: Bool {
        !confirmPassword.isEmpty && newPassword != confirmPassword
    }

    private var canSave: Bool {
        !currentPassword.isEmpty
            && !newPassword.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && newPassword == confirmPassword
            && !isSaving
    }

    var body: some View {
        Form {
            Section {
                SecureField("Aktuelles Passwort", text: $currentPassword)
                    .textContentType(.password)
                SecureField("Neues Passwort", text: $newPassword)
                    .textContentType(.newPassword)
                SecureField("Neues Passwort bestätigen", text: $confirmPassword)
                    .textContentType(.newPassword)
            } footer: {
                if passwordsMismatch {
                    Text("Die neuen Passwörter stimmen nicht überein.")
                        .foregroundStyle(.red)
                }
            }

            if let errorMessage {
                Section {
                    Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                }
            }
        }
        .navigationTitle("Passwort ändern")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button {
                    save()
                } label: {
                    if isSaving {
                        ProgressView()
                    } else {
                        Text("Speichern")
                    }
                }
                .disabled(!canSave)
            }
        }
    }

    private func save() {
        guard canSave else { return }
        errorMessage = nil
        isSaving = true
        Task {
            defer { isSaving = false }
            do {
                let success = try await authStore.changePassword(
                    currentPassword: currentPassword,
                    newPassword: newPassword
                )
                if success {
                    onSuccess()
                    dismiss()
                }
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}
