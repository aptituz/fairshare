// Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
// SPDX-License-Identifier: GPL-3.0-only

import Foundation
import Observation
import SwiftUI

enum AppAppearance: String, CaseIterable, Identifiable, Sendable {
    case light
    case dark
    case system

    var id: String { rawValue }

    var title: String {
        switch self {
        case .light:
            return "Hell"
        case .dark:
            return "Dunkel"
        case .system:
            return "System"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .light:
            return .light
        case .dark:
            return .dark
        case .system:
            return nil
        }
    }
}

@MainActor
@Observable
final class AppearanceStore {
    private static let storageKey = "fairshare.appearance"

    private let userDefaults: UserDefaults

    var appearance: AppAppearance {
        didSet {
            userDefaults.set(appearance.rawValue, forKey: Self.storageKey)
        }
    }

    init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
        if let saved = userDefaults.string(forKey: Self.storageKey),
            let parsed = AppAppearance(rawValue: saved)
        {
            self.appearance = parsed
        } else {
            self.appearance = .light
        }
    }
}
