import Foundation
import os

@MainActor
@Observable
final class DictationHistory {
    struct Entry: Identifiable, Codable {
        let id: UUID
        let text: String
        let timestamp: Date
        let outputMode: String

        init(id: UUID = UUID(), text: String, timestamp: Date = Date(), outputMode: String) {
            self.id = id
            self.text = text
            self.timestamp = timestamp
            self.outputMode = outputMode
        }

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

    private struct StorageFormat: Codable {
        var version: Int = 1
        var entries: [Entry]
    }

    private(set) var entries: [Entry] = []
    private let maxEntries = 500
    private let storageURL: URL

    init(storageDirectory: URL? = nil) {
        let dir = storageDirectory ?? Self.defaultStorageDirectory()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        storageURL = dir.appendingPathComponent("history.json")
        loadFromDisk()
    }

    func add(text: String, outputMode: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        let entry = Entry(text: trimmed, outputMode: outputMode)
        entries.insert(entry, at: 0)

        if entries.count > maxEntries {
            entries = Array(entries.prefix(maxEntries))
        }
        saveToDisk()
    }

    func remove(id: UUID) {
        entries.removeAll { $0.id == id }
        saveToDisk()
    }

    func clear() {
        entries.removeAll()
        saveToDisk()
    }

    // MARK: - Persistence

    private func loadFromDisk() {
        guard FileManager.default.fileExists(atPath: storageURL.path) else { return }
        do {
            let data = try Data(contentsOf: storageURL)
            guard !data.isEmpty else { return }
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let storage = try decoder.decode(StorageFormat.self, from: data)
            entries = Array(storage.entries.prefix(maxEntries))
        } catch {
            Log.persistence.error("Failed to load history: \(error.localizedDescription, privacy: .public)")
            entries = []
        }
    }

    private func saveToDisk() {
        do {
            let storage = StorageFormat(entries: entries)
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(storage)
            try data.write(to: storageURL, options: .atomic)
        } catch {
            Log.persistence.error("Failed to save history: \(error.localizedDescription, privacy: .public)")
        }
    }

    private static func defaultStorageDirectory() -> URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return appSupport.appendingPathComponent("localvoxtral")
    }
}
