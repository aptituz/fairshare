// Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
// SPDX-License-Identifier: GPL-3.0-only

import XCTest
@testable import Fairshare

@MainActor
final class AppearanceStoreTests: XCTestCase {
    private func makeDefaults() -> UserDefaults {
        let suiteName = "com.fairshare.tests.appearance.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName) ?? .standard
        addTeardownBlock {
            UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName)
        }
        return defaults
    }

    func testDefaultsToLightAndPersistsSelection() {
        let defaults = makeDefaults()
        let store = AppearanceStore(userDefaults: defaults)
        XCTAssertEqual(store.appearance, .light)
        XCTAssertEqual(store.appearance.colorScheme, .light)

        store.appearance = .dark
        let reloadedDark = AppearanceStore(userDefaults: defaults)
        XCTAssertEqual(reloadedDark.appearance, .dark)
        XCTAssertEqual(reloadedDark.appearance.colorScheme, .dark)

        reloadedDark.appearance = .system
        let reloadedSystem = AppearanceStore(userDefaults: defaults)
        XCTAssertEqual(reloadedSystem.appearance, .system)
        XCTAssertNil(reloadedSystem.appearance.colorScheme)
    }
}
