// Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
// SPDX-License-Identifier: GPL-3.0-only

import XCTest
@testable import Fairshare

@MainActor
final class ServerConfigurationStoreTests: XCTestCase {
    private func makeDefaults() -> UserDefaults {
        let suiteName = "com.fairshare.tests.serverconfig.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName) ?? .standard
        addTeardownBlock {
            UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName)
        }
        return defaults
    }

    func testDefaultsToProductionServer() {
        let defaults = makeDefaults()
        let store = ServerConfigurationStore(userDefaults: defaults)
        XCTAssertEqual(store.baseURLString, "https://fairshare.schoenfeld.online/fairshare")
    }

    func testNormalizesTrailingSlashAndPreservesSubpath() throws {
        let defaults = makeDefaults()
        let store = ServerConfigurationStore(userDefaults: defaults, allowInsecureLocalHTTP: false)
        let url = try store.updateBaseURL("  https://budget.example.com/fairshare///  ")
        XCTAssertEqual(url.absoluteString, "https://budget.example.com/fairshare")

        let reloaded = ServerConfigurationStore(userDefaults: defaults, allowInsecureLocalHTTP: false)
        XCTAssertEqual(reloaded.baseURLString, "https://budget.example.com/fairshare")
    }

    func testRejectsInvalidURLs() {
        let defaults = makeDefaults()
        let store = ServerConfigurationStore(userDefaults: defaults, allowInsecureLocalHTTP: false)
        XCTAssertThrowsError(try store.updateBaseURL("ftp://example.com")) { error in
            XCTAssertEqual(error as? ServerConfigurationError, .invalidURL)
        }
        XCTAssertThrowsError(try store.updateBaseURL("not-a-url")) { error in
            XCTAssertEqual(error as? ServerConfigurationError, .invalidURL)
        }
        XCTAssertThrowsError(try store.updateBaseURL("")) { error in
            XCTAssertEqual(error as? ServerConfigurationError, .invalidURL)
        }
    }

    func testRejectsEmbeddedCredentialsInURL() {
        let defaults = makeDefaults()
        let store = ServerConfigurationStore(userDefaults: defaults, allowInsecureLocalHTTP: true)
        XCTAssertThrowsError(try store.updateBaseURL("https://user:pass@example.com/fairshare")) { error in
            XCTAssertEqual(error as? ServerConfigurationError, .credentialsNotAllowed)
        }
        XCTAssertThrowsError(try store.updateBaseURL("https://user@example.com/fairshare")) { error in
            XCTAssertEqual(error as? ServerConfigurationError, .credentialsNotAllowed)
        }
    }

    func testReleaseModeRejectsAllCleartextHTTPURLs() {
        let defaults = makeDefaults()
        let store = ServerConfigurationStore(userDefaults: defaults, allowInsecureLocalHTTP: false)
        XCTAssertThrowsError(try store.updateBaseURL("http://localhost:8080")) { error in
            XCTAssertEqual(error as? ServerConfigurationError, .insecureSchemeNotAllowed)
        }
        XCTAssertThrowsError(try store.updateBaseURL("http://192.168.1.20:8080")) { error in
            XCTAssertEqual(error as? ServerConfigurationError, .insecureSchemeNotAllowed)
        }
        XCTAssertThrowsError(try store.updateBaseURL("http://example.com/fairshare")) { error in
            XCTAssertEqual(error as? ServerConfigurationError, .insecureSchemeNotAllowed)
        }
    }

    func testDebugModeAllowsLocalHTTPAndRejectsRemoteHTTP() throws {
        let defaults = makeDefaults()
        let store = ServerConfigurationStore(userDefaults: defaults, allowInsecureLocalHTTP: true)
        XCTAssertEqual(try store.updateBaseURL("http://localhost:8080").absoluteString, "http://localhost:8080")
        XCTAssertEqual(try store.updateBaseURL("http://127.0.0.1:8080").absoluteString, "http://127.0.0.1:8080")
        XCTAssertEqual(try store.updateBaseURL("http://192.168.1.50:8080").absoluteString, "http://192.168.1.50:8080")
        XCTAssertEqual(try store.updateBaseURL("http://devbox.local:8080").absoluteString, "http://devbox.local:8080")

        XCTAssertThrowsError(try store.updateBaseURL("http://example.com/fairshare")) { error in
            XCTAssertEqual(error as? ServerConfigurationError, .insecureSchemeNotAllowed)
        }
        XCTAssertThrowsError(try store.updateBaseURL("http://10.evil.com/fairshare")) { error in
            XCTAssertEqual(error as? ServerConfigurationError, .insecureSchemeNotAllowed)
        }
    }

    func testDisallowedPersistedURLFallsBackToDefault() {
        let defaults = makeDefaults()
        defaults.set("http://localhost:8080", forKey: "fairshare.serverBaseURL")
        let releaseStore = ServerConfigurationStore(userDefaults: defaults, allowInsecureLocalHTTP: false)
        XCTAssertEqual(releaseStore.baseURLString, ServerConfigurationStore.defaultBaseURLString)
    }
}
