import AppKit
import SwiftUI

/// A searchable history window that doesn't steal keyboard focus from the active app.
@MainActor
final class DictationHistoryWindowController {
    private var panel: NSPanel?
    private let history: DictationHistory
    nonisolated(unsafe) private var notificationObserver: NSObjectProtocol?

    init(history: DictationHistory) {
        self.history = history
        notificationObserver = NotificationCenter.default.addObserver(
            forName: .openDictationHistory,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.showWindow()
            }
        }
    }

    deinit {
        if let observer = notificationObserver {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    func showWindow() {
        NSApp.activate(ignoringOtherApps: true)
        if let existingPanel = panel, existingPanel.isVisible {
            existingPanel.makeKeyAndOrderFront(nil)
            return
        }

        let contentView = DictationHistoryWindowView(history: history)
        let hostingView = NSHostingView(rootView: contentView)

        let newPanel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 420, height: 500),
            styleMask: [.titled, .closable, .resizable, .utilityWindow],
            backing: .buffered,
            defer: true
        )
        newPanel.title = "Dictation History"
        newPanel.contentView = hostingView
        newPanel.isReleasedWhenClosed = false
        newPanel.level = .floating
        newPanel.center()
        newPanel.makeKeyAndOrderFront(nil)
        panel = newPanel
    }
}

private struct DictationHistoryWindowView: View {
    let history: DictationHistory
    @State private var searchText = ""

    private var filteredEntries: [DictationHistory.Entry] {
        if searchText.isEmpty { return history.entries }
        return history.entries.filter {
            $0.text.localizedCaseInsensitiveContains(searchText)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Search field
            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("Search history...", text: $searchText)
                    .textFieldStyle(.plain)
                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(8)

            Divider()

            if filteredEntries.isEmpty {
                Spacer()
                Text(searchText.isEmpty ? "No history yet" : "No matches")
                    .foregroundStyle(.secondary)
                Spacer()
            } else {
                List(filteredEntries) { entry in
                    HistoryEntryRow(entry: entry, onDelete: {
                        history.remove(id: entry.id)
                    })
                }
                .listStyle(.plain)
            }
        }
        .frame(minWidth: 300, minHeight: 200)
    }
}

private struct HistoryEntryRow: View {
    let entry: DictationHistory.Entry
    let onDelete: () -> Void

    @State private var showCopied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(entry.text)
                .font(.system(size: 13))
                .lineLimit(3)
            HStack {
                Text(entry.timeAgo)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                Text("·")
                    .foregroundStyle(.secondary)
                Text(entry.outputMode)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                Spacer()
                if showCopied {
                    Text("Copied!")
                        .font(.system(size: 11))
                        .foregroundStyle(.green)
                }
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .onTapGesture {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(entry.text, forType: .string)
            showCopied = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                showCopied = false
            }
        }
        .contextMenu {
            Button("Copy") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(entry.text, forType: .string)
            }
            Button("Delete", role: .destructive) {
                onDelete()
            }
        }
    }
}
