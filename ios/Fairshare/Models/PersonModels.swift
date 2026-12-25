// Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
// SPDX-License-Identifier: GPL-3.0-only

import Foundation

struct PersonResponse: Codable, Equatable, Identifiable, Hashable, Sendable {
    let id: Int64?
    let name: String
    let username: String
    let hasPassword: Bool
}

struct CreatePersonRequest: Codable, Equatable, Sendable {
    let name: String
}

struct UpdatePersonRequest: Codable, Equatable, Sendable {
    let name: String
    let username: String
}

struct SetPersonPasswordRequest: Codable, Equatable, Sendable {
    let newPassword: String
}
