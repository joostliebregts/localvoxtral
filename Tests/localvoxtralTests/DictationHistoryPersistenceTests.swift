import XCTest
@testable import localvoxtral

@MainActor
final class DictationHistoryPersistenceTests: XCTestCase {
    private var tempDir: URL!

    override func setUp() {
        super.setUp()
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("test-history-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: tempDir)
        super.tearDown()
    }

    func testSaveAndLoadRoundtrip() {
        let history = DictationHistory(storageDirectory: tempDir)
        history.add(text: "Hello world", outputMode: "Overlay Buffer")
        history.add(text: "Second entry", outputMode: "Live Auto-Paste")

        let history2 = DictationHistory(storageDirectory: tempDir)
        XCTAssertEqual(history2.entries.count, 2)
        XCTAssertEqual(history2.entries[0].text, "Second entry")
        XCTAssertEqual(history2.entries[1].text, "Hello world")
    }

    func testRotationAt500Entries() {
        let history = DictationHistory(storageDirectory: tempDir)
        for i in 0..<510 {
            history.add(text: "Entry \(i)", outputMode: "test")
        }

        XCTAssertEqual(history.entries.count, 500)
        XCTAssertEqual(history.entries[0].text, "Entry 509")
    }

    func testCorruptFileRecovery() {
        let historyFile = tempDir.appendingPathComponent("history.json")
        try! "not valid json".write(to: historyFile, atomically: true, encoding: .utf8)

        let history = DictationHistory(storageDirectory: tempDir)
        XCTAssertEqual(history.entries.count, 0, "Should start empty after corrupt file")

        history.add(text: "Recovery test", outputMode: "test")
        XCTAssertEqual(history.entries.count, 1)
    }

    func testEmptyFileHandling() {
        let historyFile = tempDir.appendingPathComponent("history.json")
        try! "".write(to: historyFile, atomically: true, encoding: .utf8)

        let history = DictationHistory(storageDirectory: tempDir)
        XCTAssertEqual(history.entries.count, 0)
    }
}
