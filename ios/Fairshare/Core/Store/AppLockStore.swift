// Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
// SPDX-License-Identifier: GPL-3.0-only

import Foundation
import LocalAuthentication
import Observation
import SwiftUI

enum BiometryKind: Equatable, Sendable {
    case none
    case touchID
    case faceID
    case opticID

    var displayName: String {
        switch self {
        case .faceID:
            return "Face ID"
        case .touchID:
            return "Touch ID"
        case .opticID:
            return "Optic ID"
        case .none:
            return "Gerätecode"
        }
    }

    var lockOptionLabel: String {
        switch self {
        case .faceID:
            return "Face ID & Code"
        case .touchID:
            return "Touch ID & Code"
        case .opticID:
            return "Optic ID & Code"
        case .none:
            return "Gerätecode"
        }
    }

    var systemImage: String {
        switch self {
        case .faceID:
            return "faceid"
        case .touchID:
            return "touchid"
        case .opticID:
            return "opticid"
        case .none:
            return "lock.fill"
        }
    }
}

struct DeviceAuthCapabilities: Equatable, Sendable {
    let isAvailable: Bool
    let biometryKind: BiometryKind
}

enum DeviceAuthResult: Equatable, Sendable {
    case success
    case cancelled
    case failed(String)
}

protocol DeviceAuthenticating: Sendable {
    func capabilities() -> DeviceAuthCapabilities
    func authenticate(reason: String) async -> DeviceAuthResult
}

final class LocalAuthenticationDeviceAuthenticator: DeviceAuthenticating, Sendable {
    func capabilities() -> DeviceAuthCapabilities {
        let context = LAContext()
        var error: NSError?
        let canEvaluate = context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error)
        let biometry: BiometryKind
        switch context.biometryType {
        case .faceID:
            biometry = .faceID
        case .touchID:
            biometry = .touchID
        case .opticID:
            biometry = .opticID
        case .none:
            biometry = .none
        @unknown default:
            biometry = .none
        }
        return DeviceAuthCapabilities(isAvailable: canEvaluate, biometryKind: biometry)
    }

    func authenticate(reason: String) async -> DeviceAuthResult {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            return .failed(
                error?.localizedDescription
                    ?? "Gerätecode oder biometrische Authentifizierung ist nicht verfügbar."
            )
        }

        do {
            let authenticated = try await context.evaluatePolicy(
                .deviceOwnerAuthentication,
                localizedReason: reason
            )
            return authenticated ? .success : .failed("Authentifizierung fehlgeschlagen.")
        } catch let laError as LAError {
            switch laError.code {
            case .userCancel, .appCancel, .systemCancel:
                return .cancelled
            case .passcodeNotSet:
                return .failed("Bitte richte zuerst einen Gerätecode in den iOS-Einstellungen ein.")
            case .biometryNotAvailable, .biometryNotEnrolled:
                return .failed("Biometrische Authentifizierung ist auf diesem Gerät nicht verfügbar.")
            case .biometryLockout:
                return .failed("Zu viele Fehlversuche. Bitte entsperre dein Gerät mit dem Code.")
            default:
                return .failed(laError.localizedDescription)
            }
        } catch {
            return .failed(error.localizedDescription)
        }
    }
}

enum AppLockTimeout: Int, CaseIterable, Identifiable, Sendable {
    case immediately = 0
    case oneMinute = 60
    case fiveMinutes = 300

    var id: Int { rawValue }

    var seconds: TimeInterval {
        TimeInterval(rawValue)
    }

    var title: String {
        switch self {
        case .immediately:
            return "Sofort"
        case .oneMinute:
            return "Nach 1 Minute"
        case .fiveMinutes:
            return "Nach 5 Minuten"
        }
    }
}

@MainActor
@Observable
final class AppLockStore {
    private static let enabledStorageKey = "fairshare.appLockEnabled"
    private static let timeoutStorageKey = "fairshare.appLockTimeout"

    private let userDefaults: UserDefaults
    private let authenticator: DeviceAuthenticating
    private let now: @Sendable () -> Date

    private(set) var isEnabled: Bool
    var timeout: AppLockTimeout {
        didSet {
            userDefaults.set(timeout.rawValue, forKey: Self.timeoutStorageKey)
        }
    }

    private(set) var isLocked: Bool
    private(set) var isAuthenticating = false
    private(set) var errorMessage: String?
    private(set) var capabilities: DeviceAuthCapabilities

    private var backgroundedAt: Date?

    init(
        userDefaults: UserDefaults = .standard,
        authenticator: DeviceAuthenticating = LocalAuthenticationDeviceAuthenticator(),
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.userDefaults = userDefaults
        self.authenticator = authenticator
        self.now = now

        let savedEnabled = userDefaults.bool(forKey: Self.enabledStorageKey)
        let savedTimeoutRaw = userDefaults.object(forKey: Self.timeoutStorageKey) as? Int
        self.isEnabled = savedEnabled
        self.timeout = savedTimeoutRaw.flatMap(AppLockTimeout.init(rawValue:)) ?? .immediately
        self.isLocked = savedEnabled
        self.capabilities = authenticator.capabilities()
    }

    func refreshCapabilities() {
        capabilities = authenticator.capabilities()
    }

    @discardableResult
    func setEnabled(_ enable: Bool) async -> Bool {
        guard enable != isEnabled else {
            return true
        }
        guard !isAuthenticating else {
            return false
        }

        errorMessage = nil
        refreshCapabilities()

        if enable && !capabilities.isAvailable {
            errorMessage = "Bitte richte zuerst Face ID, Touch ID oder einen Gerätecode in den iOS-Einstellungen ein."
            return false
        }

        isAuthenticating = true
        defer { isAuthenticating = false }

        let reason =
            enable
            ? "Bestätige deine Identität, um die App-Sperre zu aktivieren."
            : "Bestätige deine Identität, um die App-Sperre zu deaktivieren."

        let result = await authenticator.authenticate(reason: reason)
        switch result {
        case .success:
            isEnabled = enable
            userDefaults.set(enable, forKey: Self.enabledStorageKey)
            if !enable {
                isLocked = false
                backgroundedAt = nil
            }
            return true
        case .cancelled:
            return false
        case let .failed(message):
            errorMessage = message
            return false
        }
    }

    @discardableResult
    func unlock() async -> Bool {
        guard isLocked else {
            return true
        }
        guard !isAuthenticating else {
            return false
        }

        errorMessage = nil
        isAuthenticating = true
        defer { isAuthenticating = false }

        let result = await authenticator.authenticate(reason: "Entsperre Fairshare, um deine Finanzdaten anzuzeigen.")
        switch result {
        case .success:
            isLocked = false
            backgroundedAt = nil
            return true
        case .cancelled:
            return false
        case let .failed(message):
            errorMessage = message
            return false
        }
    }

    func lockNow() {
        guard isEnabled else { return }
        isLocked = true
        backgroundedAt = nil
        errorMessage = nil
    }

    func handleScenePhaseChange(_ phase: ScenePhase, isAuthenticated: Bool) {
        switch phase {
        case .background:
            guard isEnabled, isAuthenticated else {
                backgroundedAt = nil
                return
            }
            if timeout == .immediately {
                isLocked = true
                backgroundedAt = nil
            } else if !isLocked {
                backgroundedAt = now()
            }
        case .active:
            refreshCapabilities()
            guard isEnabled, isAuthenticated else {
                backgroundedAt = nil
                return
            }
            if let backgroundedAt {
                if now().timeIntervalSince(backgroundedAt) >= timeout.seconds {
                    isLocked = true
                }
                self.backgroundedAt = nil
            }
        case .inactive:
            break
        @unknown default:
            break
        }
    }

    func handleAuthStateChanged(isAuthenticated: Bool) {
        if isAuthenticated {
            refreshCapabilities()
            if userDefaults.object(forKey: Self.enabledStorageKey) == nil, capabilities.isAvailable {
                isEnabled = true
                userDefaults.set(true, forKey: Self.enabledStorageKey)
            }
        } else {
            isLocked = false
            backgroundedAt = nil
            errorMessage = nil
        }
    }
}
