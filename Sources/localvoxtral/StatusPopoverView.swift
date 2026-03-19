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

    private var statusIcon: String {
        switch viewModel.realtimeSessionIndicatorState {
        case .connected: return "circle.fill"
        case .recentFailure: return "exclamationmark.circle.fill"
        case .idle:
            return viewModel.isNetworkConnected ? "circle" : "wifi.slash"
        }
    }

    private var modeIcon: String {
        viewModel.settings.dictationOutputMode == .overlayBuffer
            ? "text.bubble" : "keyboard"
    }

    var body: some View {
        Group {
            Button(dictationButtonTitle) {
                if !viewModel.isFinalizingStop, !viewModel.isConnectingRealtimeSession {
                    viewModel.toggleDictation()
                }
            }
            .disabled(viewModel.isFinalizingStop || viewModel.isConnectingRealtimeSession)

            Divider()

            // Output mode — flat toggle buttons, no submenu
            Button {
                viewModel.settings.dictationOutputMode = .overlayBuffer
            } label: {
                if viewModel.settings.dictationOutputMode == .overlayBuffer {
                    Label("Overlay Buffer", systemImage: "checkmark")
                } else {
                    Text("Overlay Buffer")
                }
            }

            Button {
                viewModel.settings.dictationOutputMode = .liveAutoPaste
            } label: {
                if viewModel.settings.dictationOutputMode == .liveAutoPaste {
                    Label("Live Auto-Paste", systemImage: "checkmark")
                } else {
                    Text("Live Auto-Paste")
                }
            }

            Divider()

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

            Menu("History (\(viewModel.dictationHistory.entries.count))") {
                if viewModel.dictationHistory.entries.isEmpty {
                    Text("No dictations yet")
                } else {
                    ForEach(viewModel.dictationHistory.entries) { entry in
                        Button {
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

            // Status — use Label with system image (menu-compatible)
            Label("Status: \(viewModel.statusText)", systemImage: statusIcon)

            if !viewModel.isNetworkConnected {
                Label("Network: Disconnected", systemImage: "wifi.slash")
            }

            if let lastError = viewModel.lastError {
                Text(lastError)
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

    private func openAccessibilitySettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") else {
            return
        }
        NSWorkspace.shared.open(url)
    }
}
