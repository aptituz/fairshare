// Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
// SPDX-License-Identifier: GPL-3.0-only

import XCTest
@testable import Fairshare

@MainActor
final class ServerConfigurationStoreTests: XCTestCase {
    private var suiteName: String!
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        suiteName = "com.fairshare.tests.serverconfig.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    func testDefaultsToProductionServer() {
        let store = ServerConfigurationStore(userDefaults: defaults)
        XCTAssertEqual(store.baseURLString, "https://fairshare.schoenfeld.online/fairshare")
    }

    func testNormalizesTrailingSlashAndPreservesSubpath() throws {
        let store = ServerConfigurationStore(userDefaults: defaults)
        let url = try store.updateBaseURL("  https://budget.example.com/fairshare///  ")
        XCTAssertEqual(url.absoluteString, "https://budget.example.com/fairshare")

        let reloaded = ServerConfigurationStore(userDefaults: defaults)
        XCTAssertEqual(reloaded.baseURLString, "https://budget.example.com/fairshare")
    }

    func testRejectsInvalidURLs() {
        let store = ServerConfigurationStore(userDefaults: defaults)
        XCTAssertThrowsError(try store.updateBaseURL("ftp://example.com"))
        XCTAssertThrowsError(try store.updateBaseURL("not-a-url"))
        XCTAssertThrowsError(try store.updateBaseURL(""))
    }
}
