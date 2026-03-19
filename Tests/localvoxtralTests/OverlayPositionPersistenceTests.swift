import Foundation
import XCTest
@testable import localvoxtral

@MainActor
final class OverlayPositionPersistenceTests: XCTestCase {
    private var defaults: UserDefaults!
    private var defaultsSuiteName = ""

    override func setUp() async throws {
        try await super.setUp()
        defaultsSuiteName = "localvoxtral.OverlayPositionPersistenceTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: defaultsSuiteName)!
        defaults.removePersistentDomain(forName: defaultsSuiteName)
        self.defaults = defaults
    }

    override func tearDown() async throws {
        defaults?.removePersistentDomain(forName: defaultsSuiteName)
        defaults = nil
        defaultsSuiteName = ""
        try await super.tearDown()
    }

    private func makeStore() -> SettingsStore {
        SettingsStore(defaults: defaults, environment: [:])
    }

    func testOverlayPositionSavedToDefaults() {
        let store = makeStore()

        store.overlayLastX = 123.5
        store.overlayLastY = 456.0
        store.overlayPositionSaved = true

        // Recreate store from same defaults to verify persistence
        let store2 = makeStore()
        XCTAssertEqual(store2.overlayLastX, 123.5, accuracy: 0.001)
        XCTAssertEqual(store2.overlayLastY, 456.0, accuracy: 0.001)
        XCTAssertTrue(store2.overlayPositionSaved)
    }

    func testOverlayPositionDefaultsToNotSaved() {
        let store = makeStore()
        XCTAssertFalse(store.overlayPositionSaved)
    }
}
