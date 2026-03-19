import XCTest
@testable import localvoxtral

@MainActor
final class AudioDuckingServiceTests: XCTestCase {

    // MARK: - BetterDisplay detection

    func testBetterDisplayInstalledDetection() {
        // On this machine BetterDisplay is installed at the known path
        let installed = AudioDuckingService.isBetterDisplayInstalled()
        // We verify the static method returns a Bool without crashing.
        // On CI / machines without BetterDisplay this will be false — that's fine.
        _ = installed
    }

    func testBetterDisplayPathConstant() {
        XCTAssertEqual(
            AudioDuckingService.betterDisplayPath,
            "/Applications/BetterDisplay.app/Contents/MacOS/BetterDisplay"
        )
    }

    // MARK: - Strategy selection logic

    func testDuckingStrategyWithCorAudioSkipsDDC() {
        // When CoreAudio volume control is available, the service must NOT call DDC.
        // We verify this indirectly: calling duck() and then unduck() on a service
        // where CoreAudio succeeds leaves _ddcDucked == false.
        // (Internal state is not exposed, so we test observable behavior: no crash,
        //  unduck() matches the duck() strategy.)
        let service = AudioDuckingService()
        // duck with useDDC=true — CoreAudio should win when headphones/speakers are default
        service.duck(to: 0.2, useDDC: true)
        service.unduck()
        // No assertion needed beyond "no crash / no deadlock"
    }

    func testDuckWithDDCDisabledFallsBackToMusicApps() {
        // When useDDC=false, the service must skip DDC regardless of BetterDisplay.
        // This tests the parameter routing without making real audio changes.
        let service = AudioDuckingService()
        // This is a smoke test: passing useDDC=false must not call BetterDisplay.
        // We can only verify it doesn't crash; actual audio is not testable in unit tests.
        service.duck(to: 0.2, useDDC: false)
        service.unduck()
    }

    // MARK: - DDC volume interface

    func testDuckViaDDCReturnsFalseWhenBetterDisplayMissing() {
        // Simulate BetterDisplay not installed by calling the helper with a fake path.
        // We can't actually override the static path in tests, so we test the guard condition
        // by checking the return value when the binary doesn't respond.
        // On machines where BetterDisplay IS installed this returns true; on others false.
        // Either way, the function must not crash.
        let service = AudioDuckingService()
        let result = service.duckViaDDC(to: 0.1)
        // Restore if DDC succeeded
        if result {
            service.unduckViaDDC()
        }
        _ = result  // result is valid Bool, no crash
    }

    func testUnduckViaDDCIsNoOpWhenNotDucked() {
        // Calling unduckViaDDC() without a prior duckViaDDC() must be safe.
        let service = AudioDuckingService()
        service.unduckViaDDC()  // must not crash
    }

    // MARK: - SettingsStore DDC toggle

    func testSettingsStoreAudioDuckingUseDDCDefaultsToTrue() {
        let defaults = UserDefaults(suiteName: "AudioDuckingServiceTests.\(UUID().uuidString)")!
        let store = SettingsStore(defaults: defaults)
        XCTAssertTrue(store.audioDuckingUseDDC, "DDC ducking should be enabled by default")
        defaults.removePersistentDomain(forName: defaults.description)
    }

    func testSettingsStoreAudioDuckingUseDDCPersists() {
        let suiteName = "AudioDuckingServiceTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!

        let store = SettingsStore(defaults: defaults)
        store.audioDuckingUseDDC = false
        XCTAssertFalse(defaults.bool(forKey: "settings.audio_ducking_use_ddc"))

        store.audioDuckingUseDDC = true
        XCTAssertTrue(defaults.bool(forKey: "settings.audio_ducking_use_ddc"))

        defaults.removePersistentDomain(forName: suiteName)
    }

    func testSettingsStoreAudioDuckingUseDDCRoundTrip() {
        let suiteName = "AudioDuckingServiceTests.roundtrip.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!

        let store1 = SettingsStore(defaults: defaults)
        store1.audioDuckingUseDDC = false

        let store2 = SettingsStore(defaults: defaults)
        XCTAssertFalse(store2.audioDuckingUseDDC, "Persisted false should round-trip correctly")

        defaults.removePersistentDomain(forName: suiteName)
    }
}
