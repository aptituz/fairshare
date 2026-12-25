// Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
// SPDX-License-Identifier: GPL-3.0-only

import XCTest
@testable import Fairshare

@MainActor
final class AppearanceStoreTests: XCTestCase {
    private var suiteName = ""
    private var defaults: UserDefaults = .standard

    override func setUp() {
        super.setUp()
        suiteName = "com.fairshare.tests.appearance.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName) ?? .standard
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    func testDefaultsToLightAndPersistsSelection() {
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
