// Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
// SPDX-License-Identifier: GPL-3.0-only

import Foundation
import Observation

enum AuthPhase: Equatable {
    case checkingSession
    case unauthenticated
    case authenticated(AuthUserResponse)
}

@MainActor
@Observable
final class AuthStore {
    private let api: FairshareAPIProviding
    let serverConfig: ServerConfigurationStore

    private(set) var phase: AuthPhase = .checkingSession
    private(set) var statusLoaded = false
    private(set) var setupRequired = false
    private(set) var isSubmitting = false
    private(set) var errorMessage: String?

    init(
        api: FairshareAPIProviding,
        serverConfig: ServerConfigurationStore
    ) {
        self.api = api
        self.serverConfig = serverConfig
    }

    var currentUser: AuthUserResponse? {
        if case let .authenticated(user) = phase {
            return user
        }
        return nil
    }

    var isAuthenticated: Bool {
        currentUser != nil
    }

    func bootstrap() async {
        phase = .checkingSession
        errorMessage = nil
        await api.setBaseURL(serverConfig.baseURL)

        let statusSuccess = await refreshAuthStatus()
        guard statusSuccess else {
            phase = .unauthenticated
            return
        }

        let hasSession: Bool
        if await api.hasAccessToken() {
            hasSession = true
        } else {
            hasSession = await api.refreshAccessToken()
        }

        guard hasSession else {
            phase = .unauthenticated
            return
        }

        do {
            let user = try await api.fetchCurrentUser()
            phase = .authenticated(user)
        } catch {
            await api.logout()
            phase = .unauthenticated
        }
    }

    @discardableResult
    func refreshAuthStatus() async -> Bool {
        isSubmitting = true
        errorMessage = nil
        defer { isSubmitting = false }

        do {
            let status = try await api.fetchAuthStatus()
            setupRequired = !status.ready
            statusLoaded = true
            return true
        } catch {
            statusLoaded = false
            setupRequired = false
            errorMessage = error.localizedDescription
            return false
        }
    }

    @discardableResult
    func submitCredentials(username: String, password: String) async -> Bool {
        let trimmedUsername = username.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedUsername.isEmpty, !password.isEmpty else {
            errorMessage = "Bitte Benutzername und Passwort eingeben."
            return false
        }

        isSubmitting = true
        errorMessage = nil
        defer { isSubmitting = false }

        do {
            if setupRequired {
                _ = try await api.setup(username: trimmedUsername, password: password)
                setupRequired = false
            } else {
                _ = try await api.login(username: trimmedUsername, password: password)
            }

            let user = try await api.fetchCurrentUser()
            phase = .authenticated(user)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    @discardableResult
    func changePassword(currentPassword: String, newPassword: String) async throws -> Bool {
        guard !currentPassword.isEmpty, !newPassword.isEmpty else {
            return false
        }
        _ = try await api.changePassword(currentPassword: currentPassword, newPassword: newPassword)
        return true
    }

    func logout() async {
        await api.logout()
        errorMessage = nil
        phase = .unauthenticated
    }

    func handleSessionExpired() async {
        await api.logout()
        errorMessage = "Deine Sitzung ist abgelaufen. Bitte melde dich erneut an."
        phase = .unauthenticated
    }

    func updateServerURL(_ rawValue: String) async throws {
        let normalized = try serverConfig.updateBaseURL(rawValue)
        await api.setBaseURL(normalized)
        phase = .unauthenticated
        await refreshAuthStatus()
    }
}
