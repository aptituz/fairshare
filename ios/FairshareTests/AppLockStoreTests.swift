// Copyright (C) 2025 Patrick Schoenfeld <patrick.schoenfeld@gmail.com>
// SPDX-License-Identifier: GPL-3.0-only

import SwiftUI
import XCTest
@testable import Fairshare

private final class StubDeviceAuthenticator: DeviceAuthenticating, @unchecked Sendable {
    private let lock = NSLock()
    private var stubCapabilities: DeviceAuthCapabilities
    private var nextResult: DeviceAuthResult
    private(set) var recordedReasons: [String] = []

    init(
        capabilities: DeviceAuthCapabilities = DeviceAuthCapabilities(isAvailable: true, biometryKind: .faceID),
        nextResult: DeviceAuthResult = .success
    ) {
        self.stubCapabilities = capabilities
        self.nextResult = nextResult
    }

    func setNextResult(_ result: DeviceAuthResult) {
        lock.withLock { nextResult = result }
    }

    func setCapabilities(_ capabilities: DeviceAuthCapabilities) {
        lock.withLock { stubCapabilities = capabilities }
    }

    func capabilities() -> DeviceAuthCapabilities {
        lock.withLock { stubCapabilities }
    }

    func authenticate(reason: String) async -> DeviceAuthResult {
        lock.withLock {
            recordedReasons.append(reason)
            return nextResult
        }
    }
}

private final class MutableClock: @unchecked Sendable {
    private let lock = NSLock()
    private var currentDate: Date

    init(_ date: Date = Date(timeIntervalSince1970: 1_700_000_000)) {
        self.currentDate = date
    }

    func now() -> Date {
        lock.withLock { currentDate }
    }

    func advance(by seconds: TimeInterval) {
        lock.withLock { currentDate = currentDate.addingTimeInterval(seconds) }
    }
}

@MainActor
final class AppLockStoreTests: XCTestCase {
    func testSecurityWindowPreservesPresentedEditorAndDraft() throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.keyWindow
        let window = UIWindow(windowScene: scene)
        let root = UIViewController()
        window.rootViewController = root
        window.makeKeyAndVisible()
        defer {
            window.isHidden = true
            previous?.makeKey()
        }

        let anchor = SecurityWindow<Text>.Anchor()
        root.view.addSubview(anchor)
        let editor = UIViewController()
        let field = UITextField()
        editor.view.addSubview(field)
        root.present(editor, animated: false)
        field.text = "123,45"

        anchor.cover = Text("Locked")
        let shield = try XCTUnwrap(scene.keyWindow)
        XCTAssertGreaterThan(shield.windowLevel, window.windowLevel)
        anchor.cover = Text("Unlocking")
        XCTAssertTrue(scene.keyWindow === shield)

        anchor.cover = nil
        XCTAssertTrue(scene.keyWindow === window)
        XCTAssertTrue(root.presentedViewController === editor)
        XCTAssertEqual(field.text, "123,45")
    }


    private func makeDefaults() -> UserDefaults {
        let suiteName = "com.fairshare.tests.applock.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName) ?? .standard
        addTeardownBlock {
            UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName)
        }
        return defaults
    }

    func testDefaultsToDisabledAndUnlocked() {
        let defaults = makeDefaults()
        let store = AppLockStore(userDefaults: defaults, authenticator: StubDeviceAuthenticator())
        XCTAssertFalse(store.isEnabled)
        XCTAssertFalse(store.isLocked)
        XCTAssertEqual(store.timeout, .immediately)
    }

    func testColdLaunchStartsLockedWhenEnabled() async {
        let defaults = makeDefaults()
        let auth = StubDeviceAuthenticator(nextResult: .success)
        let store = AppLockStore(userDefaults: defaults, authenticator: auth)
        let enabled = await store.setEnabled(true)
        XCTAssertTrue(enabled)
        XCTAssertTrue(store.isEnabled)
        XCTAssertFalse(store.isLocked)

        let relaunched = AppLockStore(userDefaults: defaults, authenticator: auth)
        XCTAssertTrue(relaunched.isEnabled)
        XCTAssertTrue(relaunched.isLocked)
    }

    func testEnablingRequiresAuthenticationAndFailsWhenUnavailable() async {
        let defaults = makeDefaults()
        let unavailableAuth = StubDeviceAuthenticator(
            capabilities: DeviceAuthCapabilities(isAvailable: false, biometryKind: .none)
        )
        let store = AppLockStore(userDefaults: defaults, authenticator: unavailableAuth)

        let enabledWhenUnavailable = await store.setEnabled(true)
        XCTAssertFalse(enabledWhenUnavailable)
        XCTAssertFalse(store.isEnabled)
        XCTAssertNotNil(store.errorMessage)
        XCTAssertTrue(unavailableAuth.recordedReasons.isEmpty)

        unavailableAuth.setCapabilities(DeviceAuthCapabilities(isAvailable: true, biometryKind: .touchID))
        unavailableAuth.setNextResult(.cancelled)
        let enabledWhenCancelled = await store.setEnabled(true)
        XCTAssertFalse(enabledWhenCancelled)
        XCTAssertFalse(store.isEnabled)
        XCTAssertEqual(unavailableAuth.recordedReasons.count, 1)
    }

    func testDisablingRequiresAuthentication() async {
        let defaults = makeDefaults()
        let auth = StubDeviceAuthenticator(nextResult: .success)
        let store = AppLockStore(userDefaults: defaults, authenticator: auth)
        _ = await store.setEnabled(true)
        XCTAssertTrue(store.isEnabled)

        auth.setNextResult(.cancelled)
        let disabledCancelled = await store.setEnabled(false)
        XCTAssertFalse(disabledCancelled)
        XCTAssertTrue(store.isEnabled)

        auth.setNextResult(.success)
        let disabledSuccess = await store.setEnabled(false)
        XCTAssertTrue(disabledSuccess)
        XCTAssertFalse(store.isEnabled)
        XCTAssertFalse(store.isLocked)
    }

    func testUnlockTransitionsLockedState() async {
        let defaults = makeDefaults()
        let auth = StubDeviceAuthenticator(nextResult: .success)
        let initial = AppLockStore(userDefaults: defaults, authenticator: auth)
        _ = await initial.setEnabled(true)

        let lockedStore = AppLockStore(userDefaults: defaults, authenticator: auth)
        XCTAssertTrue(lockedStore.isLocked)

        auth.setNextResult(.failed("Fehlgeschlagen"))
        let failedUnlock = await lockedStore.unlock()
        XCTAssertFalse(failedUnlock)
        XCTAssertTrue(lockedStore.isLocked)
        XCTAssertEqual(lockedStore.errorMessage, "Fehlgeschlagen")

        auth.setNextResult(.success)
        let succeededUnlock = await lockedStore.unlock()
        XCTAssertTrue(succeededUnlock)
        XCTAssertFalse(lockedStore.isLocked)
        XCTAssertNil(lockedStore.errorMessage)
    }

    func testImmediateTimeoutLocksOnBackgroundAndNotOnInactive() async {
        let defaults = makeDefaults()
        let auth = StubDeviceAuthenticator(nextResult: .success)
        let store = AppLockStore(userDefaults: defaults, authenticator: auth)
        _ = await store.setEnabled(true)
        store.timeout = .immediately

        store.handleScenePhaseChange(.inactive, isAuthenticated: true)
        XCTAssertFalse(store.isLocked)

        store.handleScenePhaseChange(.background, isAuthenticated: true)
        XCTAssertTrue(store.isLocked)
    }

    func testDelayedTimeoutLocksOnlyAfterElapsedDuration() async {
        let defaults = makeDefaults()
        let clock = MutableClock()
        let auth = StubDeviceAuthenticator(nextResult: .success)
        let store = AppLockStore(
            userDefaults: defaults,
            authenticator: auth,
            now: { clock.now() }
        )
        _ = await store.setEnabled(true)
        store.timeout = .oneMinute

        // Short background trip (30s < 60s): stays unlocked.
        store.handleScenePhaseChange(.background, isAuthenticated: true)
        XCTAssertFalse(store.isLocked)
        clock.advance(by: 30)
        store.handleScenePhaseChange(.active, isAuthenticated: true)
        XCTAssertFalse(store.isLocked)

        // Longer background trip (65s >= 60s): locks on return.
        store.handleScenePhaseChange(.background, isAuthenticated: true)
        clock.advance(by: 65)
        store.handleScenePhaseChange(.active, isAuthenticated: true)
        XCTAssertTrue(store.isLocked)

        // Timeout choice persists across reloads.
        let reloaded = AppLockStore(userDefaults: defaults, authenticator: auth)
        XCTAssertEqual(reloaded.timeout, .oneMinute)
    }

    func testLogoutClearsLockedState() async {
        let defaults = makeDefaults()
        let auth = StubDeviceAuthenticator(nextResult: .success)
        let store = AppLockStore(userDefaults: defaults, authenticator: auth)
        _ = await store.setEnabled(true)
        store.lockNow()
        XCTAssertTrue(store.isLocked)

        store.handleAuthStateChanged(isAuthenticated: false)
        XCTAssertFalse(store.isLocked)
        XCTAssertTrue(store.isEnabled)
    }

    func testAutoEnablesAppLockAfterFirstLoginWhenAvailable() {
        let defaults = makeDefaults()
        let auth = StubDeviceAuthenticator(
            capabilities: DeviceAuthCapabilities(isAvailable: true, biometryKind: .faceID)
        )
        let store = AppLockStore(userDefaults: defaults, authenticator: auth)
        XCTAssertFalse(store.isEnabled)
        XCTAssertFalse(store.isLocked)

        store.handleAuthStateChanged(isAuthenticated: true)

        XCTAssertTrue(store.isEnabled)
        // Current login session stays unlocked; next cold launch/background will lock.
        XCTAssertFalse(store.isLocked)

        let relaunched = AppLockStore(userDefaults: defaults, authenticator: auth)
        XCTAssertTrue(relaunched.isEnabled)
        XCTAssertTrue(relaunched.isLocked)
    }

    func testDoesNotAutoEnableAfterExplicitOptOut() async {
        let defaults = makeDefaults()
        let auth = StubDeviceAuthenticator(
            capabilities: DeviceAuthCapabilities(isAvailable: true, biometryKind: .faceID),
            nextResult: .success
        )
        let store = AppLockStore(userDefaults: defaults, authenticator: auth)
        store.handleAuthStateChanged(isAuthenticated: true)
        XCTAssertTrue(store.isEnabled)

        let disabled = await store.setEnabled(false)
        XCTAssertTrue(disabled)
        XCTAssertFalse(store.isEnabled)

        store.handleAuthStateChanged(isAuthenticated: false)
        store.handleAuthStateChanged(isAuthenticated: true)
        XCTAssertFalse(store.isEnabled)
    }

    func testDoesNotAutoEnableWhenDeviceAuthUnavailable() {
        let defaults = makeDefaults()
        let auth = StubDeviceAuthenticator(
            capabilities: DeviceAuthCapabilities(isAvailable: false, biometryKind: .none)
        )
        let store = AppLockStore(userDefaults: defaults, authenticator: auth)

        store.handleAuthStateChanged(isAuthenticated: true)
        XCTAssertFalse(store.isEnabled)
        XCTAssertFalse(store.isLocked)
    }
}
