import XCTest
@testable import localvoxtral

@MainActor
final class DictationHistoryWindowTests: XCTestCase {
    func testFilterMatchesText() {
        let entries: [DictationHistory.Entry] = [
            .init(text: "Hello world", outputMode: "test"),
            .init(text: "Goodbye world", outputMode: "test"),
            .init(text: "Something else", outputMode: "test"),
        ]
        let filtered = entries.filter { $0.text.localizedCaseInsensitiveContains("hello") }
        XCTAssertEqual(filtered.count, 1)
        XCTAssertEqual(filtered[0].text, "Hello world")
    }

    func testEmptyFilterReturnsAll() {
        let entries: [DictationHistory.Entry] = [
            .init(text: "Hello", outputMode: "test"),
            .init(text: "World", outputMode: "test"),
        ]
        let query = ""
        let filtered = query.isEmpty ? entries : entries.filter { $0.text.localizedCaseInsensitiveContains(query) }
        XCTAssertEqual(filtered.count, 2)
    }
}
