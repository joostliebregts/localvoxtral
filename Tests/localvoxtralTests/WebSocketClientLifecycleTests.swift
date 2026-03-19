import Foundation
import XCTest
@testable import localvoxtral

#if DEBUG
final class WebSocketClientLifecycleTests: XCTestCase {
    private final class EventCollector: @unchecked Sendable {
        private var events: [RealtimeEvent] = []
        private let lock = NSLock()

        func append(_ event: RealtimeEvent) {
            lock.lock()
            events.append(event)
            lock.unlock()
        }

        func snapshot() -> [RealtimeEvent] {
            lock.lock()
            defer { lock.unlock() }
            return events
        }
    }

    private func makeWebSocketTask() -> (URLSession, URLSessionWebSocketTask) {
        let session = URLSession(configuration: .ephemeral)
        let url = URL(string: "ws://127.0.0.1:65535/test")!
        let task = session.webSocketTask(with: url)
        return (session, task)
    }

    func testRealtimeTerminalErrorCleansSubclassStateAndEmitsErrorThenDisconnected() {
        let client = RealtimeAPIWebSocketClient()
        let collector = EventCollector()
        client.setEventHandler { collector.append($0) }

        let (session, task) = makeWebSocketTask()
        defer {
            task.cancel()
            session.invalidateAndCancel()
        }

        client.debugPrimeConnectedStateForTesting(task: task)
        let before = client.debugStateSnapshot()
        XCTAssertTrue(before.isConnected)
        XCTAssertTrue(before.hasPingTimer)
        XCTAssertTrue(before.hasSessionReadyTimer)
        XCTAssertEqual(before.pendingMessageCount, 1)
        XCTAssertTrue(before.hasUncommittedAudio)
        XCTAssertTrue(before.isGenerationInProgress)

        client.debugHandleTerminalSocketErrorForTesting(task: task, errorMessage: "socket failed")

        let after = client.debugStateSnapshot()
        XCTAssertFalse(after.isConnected)
        XCTAssertFalse(after.hasPingTimer)
        XCTAssertFalse(after.hasSessionReadyTimer)
        XCTAssertEqual(after.pendingMessageCount, 0)
        XCTAssertFalse(after.hasUncommittedAudio)
        XCTAssertFalse(after.isGenerationInProgress)

        let events = collector.snapshot()
        XCTAssertEqual(events.count, 2)
        guard case .error(let message) = events[0] else {
            XCTFail("Expected first event to be .error")
            return
        }
        XCTAssertEqual(message, "socket failed")
        guard case .disconnected = events[1] else {
            XCTFail("Expected second event to be .disconnected")
            return
        }
    }

    func testRealtimeTerminalErrorSuppressesErrorForUserInitiatedDisconnect() {
        let client = RealtimeAPIWebSocketClient()
        let collector = EventCollector()
        client.setEventHandler { collector.append($0) }

        let (session, task) = makeWebSocketTask()
        defer {
            task.cancel()
            session.invalidateAndCancel()
        }

        client.debugPrimeConnectedStateForTesting(task: task, isUserInitiatedDisconnect: true)
        client.debugHandleTerminalSocketErrorForTesting(task: task, errorMessage: "socket failed")

        let after = client.debugStateSnapshot()
        XCTAssertFalse(after.isConnected)
        XCTAssertFalse(after.hasPingTimer)
        XCTAssertFalse(after.hasSessionReadyTimer)
        XCTAssertEqual(after.pendingMessageCount, 0)

        let events = collector.snapshot()
        XCTAssertEqual(events.count, 1)
        guard case .disconnected = events[0] else {
            XCTFail("Expected only .disconnected for user-initiated disconnect")
            return
        }
    }

    func testMlxTerminalErrorCleansSubclassStateAndEmitsErrorThenDisconnected() {
        let client = MlxAudioRealtimeWebSocketClient()
        let collector = EventCollector()
        client.setEventHandler { collector.append($0) }

        let (session, task) = makeWebSocketTask()
        defer {
            task.cancel()
            session.invalidateAndCancel()
        }

        client.debugPrimeConnectedStateForTesting(task: task)
        let before = client.debugStateSnapshot()
        XCTAssertTrue(before.isConnected)
        XCTAssertEqual(before.pendingTextMessageCount, 1)
        XCTAssertEqual(before.pendingBinaryMessageCount, 1)
        XCTAssertTrue(before.hasSentInitialConfiguration)

        client.debugHandleTerminalSocketErrorForTesting(task: task, errorMessage: "socket failed")

        let after = client.debugStateSnapshot()
        XCTAssertFalse(after.isConnected)
        XCTAssertEqual(after.pendingTextMessageCount, 0)
        XCTAssertEqual(after.pendingBinaryMessageCount, 0)
        XCTAssertFalse(after.hasSentInitialConfiguration)

        let events = collector.snapshot()
        XCTAssertEqual(events.count, 2)
        guard case .error(let message) = events[0] else {
            XCTFail("Expected first event to be .error")
            return
        }
        XCTAssertEqual(message, "socket failed")
        guard case .disconnected = events[1] else {
            XCTFail("Expected second event to be .disconnected")
            return
        }
    }

    func testMlxTerminalErrorSuppressesErrorForUserInitiatedDisconnect() {
        let client = MlxAudioRealtimeWebSocketClient()
        let collector = EventCollector()
        client.setEventHandler { collector.append($0) }

        let (session, task) = makeWebSocketTask()
        defer {
            task.cancel()
            session.invalidateAndCancel()
        }

        client.debugPrimeConnectedStateForTesting(task: task, isUserInitiatedDisconnect: true)
        client.debugHandleTerminalSocketErrorForTesting(task: task, errorMessage: "socket failed")

        let after = client.debugStateSnapshot()
        XCTAssertFalse(after.isConnected)
        XCTAssertEqual(after.pendingTextMessageCount, 0)
        XCTAssertEqual(after.pendingBinaryMessageCount, 0)
        let events = collector.snapshot()
        XCTAssertEqual(events.count, 1)
        guard case .disconnected = events[0] else {
            XCTFail("Expected only .disconnected for user-initiated disconnect")
            return
        }
    }

    // MARK: - Stale Task Identity

    func testRealtimeTerminalErrorWithStaleTaskIsNoOp() {
        let client = RealtimeAPIWebSocketClient()
        let collector = EventCollector()
        client.setEventHandler { collector.append($0) }

        let (session1, task1) = makeWebSocketTask()
        let (session2, task2) = makeWebSocketTask()
        defer {
            task1.cancel(); session1.invalidateAndCancel()
            task2.cancel(); session2.invalidateAndCancel()
        }

        // Prime with task1, then send error for task2 (stale/wrong identity)
        client.debugPrimeConnectedStateForTesting(task: task1)
        client.debugHandleTerminalSocketErrorForTesting(task: task2, errorMessage: "stale error")

        let after = client.debugStateSnapshot()
        XCTAssertTrue(after.isConnected, "State should be unchanged for stale task")
        XCTAssertTrue(after.hasPingTimer)
        XCTAssertTrue(after.hasSessionReadyTimer)

        let events = collector.snapshot()
        XCTAssertEqual(events.count, 0, "No events should be emitted for stale task")
    }

    func testMlxTerminalErrorWithStaleTaskIsNoOp() {
        let client = MlxAudioRealtimeWebSocketClient()
        let collector = EventCollector()
        client.setEventHandler { collector.append($0) }

        let (session1, task1) = makeWebSocketTask()
        let (session2, task2) = makeWebSocketTask()
        defer {
            task1.cancel(); session1.invalidateAndCancel()
            task2.cancel(); session2.invalidateAndCancel()
        }

        client.debugPrimeConnectedStateForTesting(task: task1)
        client.debugHandleTerminalSocketErrorForTesting(task: task2, errorMessage: "stale error")

        let after = client.debugStateSnapshot()
        XCTAssertTrue(after.isConnected, "State should be unchanged for stale task")
        XCTAssertTrue(after.hasSentInitialConfiguration)

        let events = collector.snapshot()
        XCTAssertEqual(events.count, 0, "No events should be emitted for stale task")
    }

    // MARK: - Double Disconnect

    func testRealtimeDoubleTerminalErrorIsNoOp() {
        let client = RealtimeAPIWebSocketClient()
        let collector = EventCollector()
        client.setEventHandler { collector.append($0) }

        let (session, task) = makeWebSocketTask()
        defer {
            task.cancel()
            session.invalidateAndCancel()
        }

        client.debugPrimeConnectedStateForTesting(task: task)
        client.debugHandleTerminalSocketErrorForTesting(task: task, errorMessage: "first error")
        client.debugHandleTerminalSocketErrorForTesting(task: task, errorMessage: "second error")

        let events = collector.snapshot()
        XCTAssertEqual(events.count, 2, "Only first error+disconnected pair should be emitted")
        guard case .error(let message) = events[0] else {
            XCTFail("Expected .error"); return
        }
        XCTAssertEqual(message, "first error")
        guard case .disconnected = events[1] else {
            XCTFail("Expected .disconnected"); return
        }
    }

    func testMlxDoubleTerminalErrorIsNoOp() {
        let client = MlxAudioRealtimeWebSocketClient()
        let collector = EventCollector()
        client.setEventHandler { collector.append($0) }

        let (session, task) = makeWebSocketTask()
        defer {
            task.cancel()
            session.invalidateAndCancel()
        }

        client.debugPrimeConnectedStateForTesting(task: task)
        client.debugHandleTerminalSocketErrorForTesting(task: task, errorMessage: "first error")
        client.debugHandleTerminalSocketErrorForTesting(task: task, errorMessage: "second error")

        let events = collector.snapshot()
        XCTAssertEqual(events.count, 2, "Only first error+disconnected pair should be emitted")
        guard case .error(let message) = events[0] else {
            XCTFail("Expected .error"); return
        }
        XCTAssertEqual(message, "first error")
        guard case .disconnected = events[1] else {
            XCTFail("Expected .disconnected"); return
        }
    }

    // MARK: - Transcription Finalization

    func testRealtimeDoneEmitsTranscriptionFinalizedAfterFinalCommit() {
        let client = RealtimeAPIWebSocketClient()
        let collector = EventCollector()
        client.setEventHandler { collector.append($0) }

        let (session, task) = makeWebSocketTask()
        defer {
            task.cancel()
            session.invalidateAndCancel()
        }

        client.debugPrimeConnectedStateForTesting(task: task)
        client.debugSetGenerationTrackingState(hasUncommittedAudio: true, isGenerationInProgress: false)
        client.sendCommit(final: true)
        client.handle(json: ["type": "transcription.done", "text": "final text"])

        let events = collector.snapshot()
        XCTAssertEqual(events.count, 2)
        guard case .finalTranscript(let text) = events[0] else {
            XCTFail("Expected first event to be .finalTranscript")
            return
        }
        XCTAssertEqual(text, "final text")
        guard case .transcriptionFinalized = events[1] else {
            XCTFail("Expected second event to be .transcriptionFinalized")
            return
        }
    }

    func testRealtimeDoneWithoutFinalCommitDoesNotEmitTranscriptionFinalized() {
        let client = RealtimeAPIWebSocketClient()
        let collector = EventCollector()
        client.setEventHandler { collector.append($0) }

        let (session, task) = makeWebSocketTask()
        defer {
            task.cancel()
            session.invalidateAndCancel()
        }

        client.debugPrimeConnectedStateForTesting(task: task)
        client.handle(json: ["type": "transcription.done"])

        XCTAssertTrue(collector.snapshot().isEmpty)
    }

    func testRealtimeTranscriptionFinalizedEmitsOnlyOnceForRepeatedDone() {
        let client = RealtimeAPIWebSocketClient()
        let collector = EventCollector()
        client.setEventHandler { collector.append($0) }

        let (session, task) = makeWebSocketTask()
        defer {
            task.cancel()
            session.invalidateAndCancel()
        }

        client.debugPrimeConnectedStateForTesting(task: task)
        client.debugSetGenerationTrackingState(hasUncommittedAudio: true, isGenerationInProgress: false)
        client.sendCommit(final: true)
        client.handle(json: ["type": "transcription.done"])
        client.handle(json: ["type": "transcription.done"])

        let events = collector.snapshot()
        XCTAssertEqual(events.count, 1)
        guard case .transcriptionFinalized = events[0] else {
            XCTFail("Expected only .transcriptionFinalized")
            return
        }
    }

    func testFinalCommitRequestedDuringInFlightGenerationFinalizesOnNextDone() {
        let client = RealtimeAPIWebSocketClient()
        let collector = EventCollector()
        client.setEventHandler { collector.append($0) }

        let (session, task) = makeWebSocketTask()
        defer {
            task.cancel()
            session.invalidateAndCancel()
        }

        client.debugPrimeConnectedStateForTesting(task: task)
        client.debugSetGenerationTrackingState(hasUncommittedAudio: true, isGenerationInProgress: true)

        client.sendCommit(final: true)
        client.handle(json: ["type": "transcription.done", "text": "in-flight complete"])

        let events = collector.snapshot()
        XCTAssertEqual(events.count, 2)
        guard case .finalTranscript(let text) = events[0] else {
            XCTFail("Expected first event to be .finalTranscript")
            return
        }
        XCTAssertEqual(text, "in-flight complete")
        guard case .transcriptionFinalized = events[1] else {
            XCTFail("Expected second event to be .transcriptionFinalized on first done")
            return
        }
    }

    func testFinalCommitRequestedDuringInFlightGenerationWithoutUncommittedAudioFinalizesOnNextDone() {
        let client = RealtimeAPIWebSocketClient()
        let collector = EventCollector()
        client.setEventHandler { collector.append($0) }

        let (session, task) = makeWebSocketTask()
        defer {
            task.cancel()
            session.invalidateAndCancel()
        }

        client.debugPrimeConnectedStateForTesting(task: task)
        client.debugSetGenerationTrackingState(hasUncommittedAudio: false, isGenerationInProgress: true)

        client.sendCommit(final: true)
        client.handle(json: ["type": "transcription.done", "text": "in-flight complete"])

        let events = collector.snapshot()
        XCTAssertEqual(events.count, 2)
        guard case .finalTranscript(let text) = events[0] else {
            XCTFail("Expected first event to be .finalTranscript")
            return
        }
        XCTAssertEqual(text, "in-flight complete")
        guard case .transcriptionFinalized = events[1] else {
            XCTFail("Expected second event to be .transcriptionFinalized on first done")
            return
        }
    }

    func testFinalCommitWithNoPendingAudioOrGenerationWaitsForDoneToFinalize() {
        let client = RealtimeAPIWebSocketClient()
        let collector = EventCollector()
        client.setEventHandler { collector.append($0) }

        let (session, task) = makeWebSocketTask()
        defer {
            task.cancel()
            session.invalidateAndCancel()
        }

        client.debugPrimeConnectedStateForTesting(task: task)
        client.debugSetGenerationTrackingState(hasUncommittedAudio: false, isGenerationInProgress: false)

        client.sendCommit(final: true)
        XCTAssertTrue(collector.snapshot().isEmpty)

        client.handle(json: ["type": "transcription.done"])

        let events = collector.snapshot()
        XCTAssertEqual(events.count, 1)
        guard case .transcriptionFinalized = events[0] else {
            XCTFail("Expected .transcriptionFinalized after done")
            return
        }
    }

    // MARK: - Sequential Disconnect/Reconnect Cycles

    func testRealtimeFiveSequentialDisconnectReconnectCycles() {
        let client = RealtimeAPIWebSocketClient()
        let collector = EventCollector()
        client.setEventHandler { collector.append($0) }

        // Verify clean initial state
        let initial = client.debugStateSnapshot()
        XCTAssertFalse(initial.isConnected)
        XCTAssertFalse(initial.hasPingTimer)
        XCTAssertFalse(initial.hasSessionReadyTimer)
        XCTAssertEqual(initial.pendingMessageCount, 0)

        for cycle in 1...5 {
            let (session, task) = makeWebSocketTask()
            defer {
                task.cancel()
                session.invalidateAndCancel()
            }

            // Prime connected state
            client.debugPrimeConnectedStateForTesting(task: task)

            let connected = client.debugStateSnapshot()
            XCTAssertTrue(connected.isConnected, "Cycle \(cycle): should be connected after prime")
            XCTAssertTrue(connected.hasPingTimer, "Cycle \(cycle): ping timer should be active")
            XCTAssertTrue(connected.hasSessionReadyTimer, "Cycle \(cycle): session ready timer should be active")
            XCTAssertEqual(connected.pendingMessageCount, 1, "Cycle \(cycle): should have pending messages")

            // Simulate disconnect
            client.debugHandleTerminalSocketErrorForTesting(task: task, errorMessage: "disconnect \(cycle)")

            let disconnected = client.debugStateSnapshot()
            XCTAssertFalse(disconnected.isConnected, "Cycle \(cycle): should be disconnected after error")
            XCTAssertFalse(disconnected.hasPingTimer, "Cycle \(cycle): ping timer should be cleared")
            XCTAssertFalse(disconnected.hasSessionReadyTimer, "Cycle \(cycle): session ready timer should be cleared")
            XCTAssertEqual(disconnected.pendingMessageCount, 0, "Cycle \(cycle): pending messages should be cleared")
            XCTAssertFalse(disconnected.hasUncommittedAudio, "Cycle \(cycle): uncommitted audio should be cleared")
            XCTAssertFalse(disconnected.isGenerationInProgress, "Cycle \(cycle): generation in progress should be cleared")
        }

        // Verify correct event count: each cycle emits .error + .disconnected = 2 per cycle × 5 cycles = 10
        let events = collector.snapshot()
        XCTAssertEqual(events.count, 10, "5 cycles × (error + disconnected) = 10 events")

        for cycleIndex in 0..<5 {
            let errorEvent = events[cycleIndex * 2]
            let disconnectedEvent = events[cycleIndex * 2 + 1]

            guard case .error(let message) = errorEvent else {
                XCTFail("Cycle \(cycleIndex + 1): expected .error at index \(cycleIndex * 2)")
                return
            }
            XCTAssertEqual(message, "disconnect \(cycleIndex + 1)", "Cycle \(cycleIndex + 1): error message mismatch")

            guard case .disconnected = disconnectedEvent else {
                XCTFail("Cycle \(cycleIndex + 1): expected .disconnected at index \(cycleIndex * 2 + 1)")
                return
            }
        }
    }

    func testMlxFiveSequentialDisconnectReconnectCycles() {
        let client = MlxAudioRealtimeWebSocketClient()
        let collector = EventCollector()
        client.setEventHandler { collector.append($0) }

        // Verify clean initial state
        let initial = client.debugStateSnapshot()
        XCTAssertFalse(initial.isConnected)
        XCTAssertEqual(initial.pendingTextMessageCount, 0)
        XCTAssertEqual(initial.pendingBinaryMessageCount, 0)
        XCTAssertFalse(initial.hasSentInitialConfiguration)

        for cycle in 1...5 {
            let (session, task) = makeWebSocketTask()
            defer {
                task.cancel()
                session.invalidateAndCancel()
            }

            // Prime connected state
            client.debugPrimeConnectedStateForTesting(task: task)

            let connected = client.debugStateSnapshot()
            XCTAssertTrue(connected.isConnected, "Cycle \(cycle): should be connected after prime")
            XCTAssertEqual(connected.pendingTextMessageCount, 1, "Cycle \(cycle): should have pending text messages")
            XCTAssertEqual(connected.pendingBinaryMessageCount, 1, "Cycle \(cycle): should have pending binary messages")
            XCTAssertTrue(connected.hasSentInitialConfiguration, "Cycle \(cycle): should have sent initial configuration")

            // Simulate disconnect
            client.debugHandleTerminalSocketErrorForTesting(task: task, errorMessage: "disconnect \(cycle)")

            let disconnected = client.debugStateSnapshot()
            XCTAssertFalse(disconnected.isConnected, "Cycle \(cycle): should be disconnected after error")
            XCTAssertEqual(disconnected.pendingTextMessageCount, 0, "Cycle \(cycle): pending text messages should be cleared")
            XCTAssertEqual(disconnected.pendingBinaryMessageCount, 0, "Cycle \(cycle): pending binary messages should be cleared")
            XCTAssertFalse(disconnected.hasSentInitialConfiguration, "Cycle \(cycle): sent initial config flag should be cleared")
        }

        // Verify correct event count: each cycle emits .error + .disconnected = 2 per cycle × 5 cycles = 10
        let events = collector.snapshot()
        XCTAssertEqual(events.count, 10, "5 cycles × (error + disconnected) = 10 events")

        for cycleIndex in 0..<5 {
            let errorEvent = events[cycleIndex * 2]
            let disconnectedEvent = events[cycleIndex * 2 + 1]

            guard case .error(let message) = errorEvent else {
                XCTFail("Cycle \(cycleIndex + 1): expected .error at index \(cycleIndex * 2)")
                return
            }
            XCTAssertEqual(message, "disconnect \(cycleIndex + 1)", "Cycle \(cycleIndex + 1): error message mismatch")

            guard case .disconnected = disconnectedEvent else {
                XCTFail("Cycle \(cycleIndex + 1): expected .disconnected at index \(cycleIndex * 2 + 1)")
                return
            }
        }
    }

    func testRealtimeStateIsCleanAfterReconnectCycleAllowingFreshUse() {
        // Verify that after a disconnect, the client is fully clean and ready for fresh connection
        let client = RealtimeAPIWebSocketClient()
        let collector = EventCollector()
        client.setEventHandler { collector.append($0) }

        let (session1, task1) = makeWebSocketTask()
        defer {
            task1.cancel()
            session1.invalidateAndCancel()
        }

        // First connection
        client.debugPrimeConnectedStateForTesting(task: task1)
        client.debugSetGenerationTrackingState(hasUncommittedAudio: true, isGenerationInProgress: true)
        client.debugHandleTerminalSocketErrorForTesting(task: task1, errorMessage: "network reset")

        // After disconnect: state must be pristine for a fresh connection
        let afterDisconnect = client.debugStateSnapshot()
        XCTAssertFalse(afterDisconnect.isConnected)
        XCTAssertFalse(afterDisconnect.hasUncommittedAudio, "Uncommitted audio must be reset to allow fresh session")
        XCTAssertFalse(afterDisconnect.isGenerationInProgress, "Generation flag must be reset to allow fresh session")
        XCTAssertEqual(afterDisconnect.pendingMessageCount, 0, "Pending messages must be drained after disconnect")

        // Reconnect with a new task — should work cleanly
        let (session2, task2) = makeWebSocketTask()
        defer {
            task2.cancel()
            session2.invalidateAndCancel()
        }

        client.debugPrimeConnectedStateForTesting(task: task2)
        let reconnected = client.debugStateSnapshot()
        XCTAssertTrue(reconnected.isConnected, "Should be able to reconnect cleanly after prior disconnect")
        XCTAssertTrue(reconnected.hasPingTimer)
        XCTAssertTrue(reconnected.hasSessionReadyTimer)
    }

    func testRealtimeConnectionStateTransitionsAreOrdered() {
        // Verify that during reconnect attempts, state is never simultaneously
        // in a half-connected state (timers on but isConnected false, or vice versa)
        let client = RealtimeAPIWebSocketClient()

        for _ in 1...3 {
            let (session, task) = makeWebSocketTask()
            defer {
                task.cancel()
                session.invalidateAndCancel()
            }

            client.debugPrimeConnectedStateForTesting(task: task)
            let connected = client.debugStateSnapshot()
            // A connected state must always have both timers active
            XCTAssertEqual(connected.isConnected, connected.hasPingTimer, "isConnected and hasPingTimer must be in sync")
            XCTAssertEqual(connected.isConnected, connected.hasSessionReadyTimer, "isConnected and hasSessionReadyTimer must be in sync")

            client.debugHandleTerminalSocketErrorForTesting(task: task, errorMessage: "reset")
            let disconnected = client.debugStateSnapshot()
            // A disconnected state must always have no timers
            XCTAssertFalse(disconnected.isConnected)
            XCTAssertFalse(disconnected.hasPingTimer, "Disconnected state must not have active ping timer")
            XCTAssertFalse(disconnected.hasSessionReadyTimer, "Disconnected state must not have active session ready timer")
        }
    }
}
#endif
