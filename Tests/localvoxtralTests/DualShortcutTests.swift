import Carbon.HIToolbox
import XCTest
@testable import localvoxtral

@MainActor
final class DualShortcutTests: XCTestCase {
    func testOverlayShortcutDefaultsMigratedFromLegacy() {
        let defaults = UserDefaults(suiteName: "test-dual-shortcut-migrate")!
        defaults.removePersistentDomain(forName: "test-dual-shortcut-migrate")
        // Simulate legacy single shortcut
        defaults.set(UInt32(kVK_Space), forKey: "settings.dictation_shortcut_key_code")
        defaults.set(UInt32(optionKey), forKey: "settings.dictation_shortcut_carbon_modifiers")

        let store = SettingsStore(defaults: defaults)
        let overlayShortcut = store.overlayBufferShortcut
        XCTAssertNotNil(overlayShortcut)
        XCTAssertEqual(overlayShortcut?.keyCode, UInt32(kVK_Space))
        XCTAssertEqual(overlayShortcut?.carbonModifierFlags, UInt32(optionKey))
    }

    func testLivePasteShortcutDefaultsToNil() {
        let defaults = UserDefaults(suiteName: "test-dual-shortcut-default")!
        defaults.removePersistentDomain(forName: "test-dual-shortcut-default")

        let store = SettingsStore(defaults: defaults)
        XCTAssertNil(store.livePasteShortcut)
    }

    func testBothShortcutsStoreIndependently() {
        let defaults = UserDefaults(suiteName: "test-dual-shortcut-independent")!
        defaults.removePersistentDomain(forName: "test-dual-shortcut-independent")

        let store = SettingsStore(defaults: defaults)

        let overlayShortcut = DictationShortcut(
            keyCode: UInt32(kVK_Space),
            carbonModifierFlags: UInt32(optionKey)
        )
        store.setOverlayBufferShortcut(overlayShortcut)

        let livePasteShortcut = DictationShortcut(
            keyCode: UInt32(kVK_Space),
            carbonModifierFlags: UInt32(optionKey | shiftKey)
        )
        store.setLivePasteShortcut(livePasteShortcut)

        XCTAssertNotNil(store.overlayBufferShortcut)
        XCTAssertNotNil(store.livePasteShortcut)
        XCTAssertEqual(store.overlayBufferShortcut?.keyCode, UInt32(kVK_Space))
        XCTAssertEqual(store.overlayBufferShortcut?.carbonModifierFlags, UInt32(optionKey))
        XCTAssertEqual(store.livePasteShortcut?.keyCode, UInt32(kVK_Space))
        XCTAssertEqual(store.livePasteShortcut?.carbonModifierFlags, UInt32(optionKey | shiftKey))

        // Verify persistence via re-read
        let store2 = SettingsStore(defaults: defaults)
        XCTAssertNotNil(store2.overlayBufferShortcut)
        XCTAssertNotNil(store2.livePasteShortcut)
        XCTAssertEqual(store2.overlayBufferShortcut?.keyCode, UInt32(kVK_Space))
        XCTAssertEqual(store2.livePasteShortcut?.carbonModifierFlags, UInt32(optionKey | shiftKey))
    }

    func testDisablingOverlayShortcutReturnsNil() {
        let defaults = UserDefaults(suiteName: "test-dual-shortcut-disable-overlay")!
        defaults.removePersistentDomain(forName: "test-dual-shortcut-disable-overlay")

        let store = SettingsStore(defaults: defaults)
        let shortcut = DictationShortcut(
            keyCode: UInt32(kVK_Space),
            carbonModifierFlags: UInt32(optionKey)
        )
        store.setOverlayBufferShortcut(shortcut)
        XCTAssertNotNil(store.overlayBufferShortcut)

        store.setOverlayBufferShortcut(nil)
        XCTAssertNil(store.overlayBufferShortcut)
    }

    func testDisablingLivePasteShortcutReturnsNil() {
        let defaults = UserDefaults(suiteName: "test-dual-shortcut-disable-livepaste")!
        defaults.removePersistentDomain(forName: "test-dual-shortcut-disable-livepaste")

        let store = SettingsStore(defaults: defaults)
        let shortcut = DictationShortcut(
            keyCode: UInt32(kVK_Space),
            carbonModifierFlags: UInt32(optionKey | shiftKey)
        )
        store.setLivePasteShortcut(shortcut)
        XCTAssertNotNil(store.livePasteShortcut)

        store.setLivePasteShortcut(nil)
        XCTAssertNil(store.livePasteShortcut)
    }

    func testMigrationDoesNotOverwriteExistingOverlayKeys() {
        let defaults = UserDefaults(suiteName: "test-dual-shortcut-no-overwrite")!
        defaults.removePersistentDomain(forName: "test-dual-shortcut-no-overwrite")

        // Set legacy shortcut
        defaults.set(UInt32(kVK_Space), forKey: "settings.dictation_shortcut_key_code")
        defaults.set(UInt32(optionKey), forKey: "settings.dictation_shortcut_carbon_modifiers")

        // Set overlay shortcut to something different BEFORE init
        defaults.set(UInt32(kVK_ANSI_D), forKey: "settings.overlay_buffer_shortcut_key_code")
        defaults.set(UInt32(cmdKey | shiftKey), forKey: "settings.overlay_buffer_shortcut_carbon_modifiers")
        defaults.set(true, forKey: "settings.overlay_buffer_shortcut_enabled")

        let store = SettingsStore(defaults: defaults)
        // Migration should NOT have overwritten the existing overlay keys
        XCTAssertEqual(store.overlayBufferShortcut?.keyCode, UInt32(kVK_ANSI_D))
        XCTAssertEqual(store.overlayBufferShortcut?.carbonModifierFlags, UInt32(cmdKey | shiftKey))
    }
}
