import AppKit
import SwiftUI

@main
struct localvoxtralApp: App {
    @State private var settingsStore: SettingsStore
    @State private var viewModel: DictationViewModel
    @State private var historyWindowController: DictationHistoryWindowController?

    init() {
        let settings = SettingsStore()
        settingsStore = settings
        let vm = DictationViewModel(settings: settings)
        viewModel = vm
        historyWindowController = DictationHistoryWindowController(history: vm.dictationHistory)
    }

    var body: some Scene {
        MenuBarExtra {
            StatusPopoverView(viewModel: viewModel)
        } label: {
            let state = viewModel.realtimeSessionIndicatorState
            switch state {
            case .idle:
                Image(systemName: "mic.circle")
                    .symbolRenderingMode(.hierarchical)
                    .accessibilityLabel("localvoxtral")
            case .connected:
                Image(systemName: "mic.circle.fill")
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.white, .green)
                    .accessibilityLabel("localvoxtral, listening")
            case .recentFailure:
                Image(systemName: "mic.slash.circle.fill")
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.white, .red)
                    .accessibilityLabel("localvoxtral, connection failed")
            }
        }
        .menuBarExtraStyle(.menu)

        Settings {
            SettingsView(settings: settingsStore, viewModel: viewModel)
                .frame(minWidth: 560, idealWidth: 580, minHeight: 380, idealHeight: 420)
        }
        .defaultSize(width: 580, height: 420)
        .restorationBehavior(.disabled)
    }
}

@MainActor
private enum MenuBarIconAsset {
    static let idleIcon: NSImage? = loadIcon(candidates: [
        "MicIconTemplate@2x",
        "MicIconTemplate",
    ], asTemplate: true)

    static let connectedIcon: NSImage? = loadIcon(candidates: [
        "MicIconTemplate_connected",
        "MicIconTemplate@2x_connected",
    ], asTemplate: false)

    static let failureIcon: NSImage? = loadIcon(candidates: [
        "MicIconTemplate_failure",
        "MicIconTemplate@2x_failure",
    ], asTemplate: false)

    private static func loadIcon(candidates: [String], asTemplate: Bool) -> NSImage? {
        let bundle = Bundle.main
        for candidate in candidates {
            guard let iconURL = bundle.url(forResource: candidate, withExtension: "png"),
                  let image = NSImage(contentsOf: iconURL)
            else {
                continue
            }
            // Plain `@2x` filenames are already point-size normalized by AppKit.
            // Custom-suffixed variants (for example `@2x_connected`) are not.
            if candidate.contains("@2x"), !candidate.hasSuffix("@2x") {
                image.size = NSSize(width: image.size.width / 2.0, height: image.size.height / 2.0)
            }
            image.isTemplate = asTemplate
            return image
        }
        return nil
    }
}
