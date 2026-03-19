import Foundation
import os

struct WakeWordMatch {
    let matchedVariant: String
    let textAfterWakeWord: String
}

@MainActor
final class WakeWordService {
    private var lastTriggerAt: Date?
    private let cooldownInterval: TimeInterval = 5.0

    func detectWakeWord(
        in text: String,
        wakeWords: [String]
    ) -> WakeWordMatch? {
        guard !text.isEmpty, !wakeWords.isEmpty else { return nil }

        if let lastTrigger = lastTriggerAt,
           Date().timeIntervalSince(lastTrigger) < cooldownInterval
        {
            return nil
        }

        let normalized = text.lowercased()
            .replacingOccurrences(of: "é", with: "e")
            .replacingOccurrences(of: "ë", with: "e")

        let scanWindow = String(normalized.suffix(60))

        for wakeWord in wakeWords {
            let normalizedWake = wakeWord.lowercased()
                .replacingOccurrences(of: "é", with: "e")

            guard let range = scanWindow.range(of: normalizedWake) else {
                continue
            }

            let afterWakeWord = String(scanWindow[range.upperBound...])
                .trimmingCharacters(in: .whitespaces)

            lastTriggerAt = Date()
            return WakeWordMatch(
                matchedVariant: wakeWord,
                textAfterWakeWord: afterWakeWord
            )
        }

        return nil
    }

    func resetCooldown() {
        lastTriggerAt = nil
    }
}
