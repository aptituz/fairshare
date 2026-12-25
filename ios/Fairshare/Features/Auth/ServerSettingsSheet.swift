// Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
// SPDX-License-Identifier: GPL-3.0-only

import SwiftUI

struct ServerSettingsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var authStore: AuthStore

    @State private var serverURLInput: String
    @State private var validationError: String?
    @State private var isSaving = false

    init(authStore: AuthStore) {
        self.authStore = authStore
        _serverURLInput = State(initialValue: authStore.serverConfig.baseURLString)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("https://example.com/fairshare", text: $serverURLInput)
                        .keyboardType(.URL)
                        .textContentType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.done)
                        .onSubmit(save)
                } header: {
                    Text("Fairshare-Server")
                } footer: {
                    #if DEBUG
                    Text(
                        "Gib die Basis-URL deines Fairshare-Backends an (z. B. https://deine-domain.de/fairshare oder lokal http://localhost:8080)."
                    )
                    #else
                    Text("Gib die HTTPS-Basis-URL deines Fairshare-Backends an (z. B. https://deine-domain.de/fairshare).")
                    #endif
                }

                if let validationError {
                    Section {
                        Label(validationError, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                    }
                }

                Section {
                    Button("Auf Standard zurücksetzen") {
                        serverURLInput = ServerConfigurationStore.defaultBaseURLString
                        validationError = nil
                    }
                }
            }
            .navigationTitle("Server-Einstellungen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Speichern") {
                        save()
                    }
                    .disabled(isSaving)
                }
            }
        }
    }

    private func save() {
        validationError = nil
        isSaving = true
        Task {
            defer { isSaving = false }
            do {
                try await authStore.updateServerURL(serverURLInput)
                dismiss()
            } catch {
                validationError = error.localizedDescription
            }
        }
    }
}
