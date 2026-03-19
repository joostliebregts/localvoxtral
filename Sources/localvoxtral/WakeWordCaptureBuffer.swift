import Foundation
import os

@MainActor
final class WakeWordCaptureBuffer {
    var capturedText = ""
    var captureStartedAt: Date?

    private var silenceTimer: Task<Void, Never>?
    private let maxCaptureTime: TimeInterval = 120.0

    var onSilenceThresholdReached: (() -> Void)?

    func start(initialText: String) {
        capturedText = initialText
        captureStartedAt = Date()
    }

    func appendText(_ text: String) {
        guard !text.isEmpty else { return }
        if !capturedText.isEmpty {
            capturedText += " "
        }
        capturedText += text
    }

    func resetSilenceTimer(threshold: TimeInterval) {
        silenceTimer?.cancel()
        silenceTimer = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(threshold))
            guard !Task.isCancelled else { return }
            self?.onSilenceThresholdReached?()
        }
    }

    var isMaxCaptureTimeExceeded: Bool {
        guard let start = captureStartedAt else { return false }
        return Date().timeIntervalSince(start) > maxCaptureTime
    }

    func reset() {
        capturedText = ""
        captureStartedAt = nil
        silenceTimer?.cancel()
        silenceTimer = nil
    }
}
