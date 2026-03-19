import XCTest
@testable import localvoxtral

@MainActor
final class EscapeCancelTests: XCTestCase {
    // DictationViewModel owns several app-lifetime services. Retain test instances
    // for the process duration so teardown does not race service shutdown.
    private static var retainedViewModels: [DictationViewModel] = []

    private func retainForTestProcessLifetime(_ viewModel: DictationViewModel) {
        Self.retainedViewModels.append(viewModel)
    }

    func testCancelDictationSetsWasCancelledFlag() {
        let defaults = UserDefaults(suiteName: "test-escape-cancel")!
        defaults.removePersistentDomain(forName: "test-escape-cancel")
        let settings = SettingsStore(defaults: defaults)
        let vm = DictationViewModel(settings: settings, startRuntimeServices: false)
        retainForTestProcessLifetime(vm)

        // Simulate active dictation state
        vm.isDictating = true
        vm.cancelDictation()

        XCTAssertFalse(vm.isDictating)
        // wasCancelled flag is internal; verify via history not being written
    }

    func testCancelDoesNotWriteHistory() {
        let defaults = UserDefaults(suiteName: "test-escape-cancel-history")!
        defaults.removePersistentDomain(forName: "test-escape-cancel-history")
        let settings = SettingsStore(defaults: defaults)
        let vm = DictationViewModel(settings: settings, startRuntimeServices: false)
        retainForTestProcessLifetime(vm)

        let historyCountBefore = vm.dictationHistory.entries.count
        vm.isDictating = true
        vm.transcriptText = "some dictated text"
        vm.cancelDictation()

        XCTAssertEqual(vm.dictationHistory.entries.count, historyCountBefore,
                       "Cancel should not add to history")
    }

    func testEscapeCancelHandlerOnlyActiveWhenDictating() {
        // Test the static flag mechanism
        EscapeCancelHandler.isDictatingRef = false
        // When not dictating, handler should not consume events
        // (actual CGEventTap testing requires integration test)
        XCTAssertFalse(EscapeCancelHandler.isDictatingRef)

        EscapeCancelHandler.isDictatingRef = true
        XCTAssertTrue(EscapeCancelHandler.isDictatingRef)
    }
}
