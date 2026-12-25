// Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
// SPDX-License-Identifier: GPL-3.0-only

import Foundation

struct AuthStatusResponse: Codable, Equatable, Sendable {
    let ready: Bool
}

struct AuthRequest: Codable, Equatable, Sendable {
    let username: String
    let password: String
}

struct SetupPasswordRequest: Codable, Equatable, Sendable {
    let username: String
    let password: String
}

struct ChangePasswordRequest: Codable, Equatable, Sendable {
    let currentPassword: String
    let newPassword: String
}

struct AuthResponse: Codable, Equatable, Sendable {
    let token: String
}

struct AuthUserResponse: Codable, Equatable, Sendable {
    let username: String
    let name: String

    var displayName: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? username : trimmed
    }
}
