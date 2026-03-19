import Foundation

/// Lightweight in-memory dictation history for quick access from the popover menu.
/// Keeps the last N dictation segments with timestamps.
@MainActor
@Observable
final class DictationHistory {
    struct Entry: Identifiable {
        let id = UUID()
        let text: String
        let timestamp: Date
        let outputMode: String

        var preview: String {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.count <= 60 { return trimmed }
            return String(trimmed.prefix(57)) + "..."
        }

        var timeAgo: String {
            let interval = Date().timeIntervalSince(timestamp)
            if interval < 60 { return "just now" }
            if interval < 3600 { return "\(Int(interval / 60))m ago" }
            if interval < 86400 { return "\(Int(interval / 3600))h ago" }
            return "\(Int(interval / 86400))d ago"
        }
    }

    private(set) var entries: [Entry] = []
    private let maxEntries = 20

    func add(text: String, outputMode: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        let entry = Entry(text: trimmed, timestamp: Date(), outputMode: outputMode)
        entries.insert(entry, at: 0)

        if entries.count > maxEntries {
            entries = Array(entries.prefix(maxEntries))
        }
    }

    func remove(id: UUID) {
        entries.removeAll { $0.id == id }
    }

    func clear() {
        entries.removeAll()
    }
}
