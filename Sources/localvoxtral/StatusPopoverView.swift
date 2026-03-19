import AppKit
import SwiftUI

struct StatusPopoverView: View {
    @Environment(\.openSettings) private var openSettings

    var viewModel: DictationViewModel

    private var hasLatestSegment: Bool {
        !viewModel.lastFinalSegment.trimmed.isEmpty
    }

    private var dictationButtonTitle: String {
        if viewModel.isFinalizingStop {
            return "Finalizing..."
        }
        if viewModel.isConnectingRealtimeSession {
            return "Connecting..."
        }
        return viewModel.isDictating ? "Stop Dictation" : "Start Dictation"
    }

    var body: some View {
        Group {
            Button(dictationButtonTitle) {
                if !viewModel.isFinalizingStop, !viewModel.isConnectingRealtimeSession {
                    viewModel.toggleDictation()
                }
            }
            .disabled(viewModel.isFinalizingStop || viewModel.isConnectingRealtimeSession)

            Menu("Microphone") {
                if viewModel.availableInputDevices.isEmpty {
                    Text("No Input Devices")
                } else {
                    ForEach(viewModel.availableInputDevices) { device in
                        Button {
                            viewModel.selectMicrophoneInput(id: device.id)
                        } label: {
                            if viewModel.selectedInputDeviceID == device.id {
                                Label(device.name, systemImage: "checkmark")
                            } else {
                                Text(device.name)
                            }
                        }
                    }
                }
            }

            Button("Copy Latest Segment") {
                viewModel.copyLatestSegment()
            }
            .disabled(!hasLatestSegment)

            if !viewModel.dictationHistory.entries.isEmpty {
                Menu("History (\(viewModel.dictationHistory.entries.count))") {
                    ForEach(viewModel.dictationHistory.entries) { entry in
                        Button {
                            // Copy to clipboard on click
                            let pasteboard = NSPasteboard.general
                            pasteboard.clearContents()
                            pasteboard.setString(entry.text, forType: .string)
                            viewModel.statusText = "Copied from history."
                        } label: {
                            Text("\(entry.preview)  ·  \(entry.timeAgo)")
                        }
                    }

                    Divider()

                    Button("Clear History") {
                        viewModel.dictationHistory.clear()
                    }
                }
            }

            Divider()

            Picker("Output Mode", selection: Binding(
                get: { viewModel.settings.dictationOutputMode },
                set: { viewModel.settings.dictationOutputMode = $0 }
            )) {
                ForEach(DictationOutputMode.allCases) { mode in
                    Text(mode.displayName).tag(mode)
                }
            }

            Divider()

            Button("Settings…") {
                NSApp.activate(ignoringOtherApps: true)
                openSettings()
            }

            if !viewModel.isAccessibilityTrusted {
                Button("Enable Accessibility…") {
                    viewModel.requestAccessibilityPermission()
                    openAccessibilitySettings()
                }
            }

            Divider()

            HStack(spacing: 6) {
                Circle()
                    .fill(connectionStatusColor)
                    .frame(width: 8, height: 8)
                Text("Status: \(viewModel.statusText)")
                    .foregroundStyle(.secondary)
            }

            if !viewModel.isNetworkConnected {
                HStack(spacing: 6) {
                    Image(systemName: "wifi.slash")
                        .foregroundStyle(.red)
                    Text("Network: Disconnected")
                        .foregroundStyle(.red)
                }
            }

            if let lastError = viewModel.lastError {
                Text(lastError)
                    .foregroundStyle(.red)
            }

            Divider()

            Button("Quit") {
                NSApplication.shared.terminate(nil)
            }
        }
        .onAppear {
            viewModel.refreshMicrophoneInputs()
            viewModel.refreshAccessibilityTrustState()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            viewModel.refreshAccessibilityTrustState()
        }
    }

    private var connectionStatusColor: Color {
        switch viewModel.realtimeSessionIndicatorState {
        case .connected:
            return .green
        case .recentFailure:
            return .red
        case .idle:
            return viewModel.isNetworkConnected ? .gray : .red
        }
    }

    private func openAccessibilitySettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") else {
            return
        }
        NSWorkspace.shared.open(url)
    }
}
