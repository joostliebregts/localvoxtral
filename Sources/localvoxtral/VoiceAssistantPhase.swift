// VoiceAssistantPhase.swift

import Foundation

enum VoiceAssistantPhase: Equatable {
    case idle
    case capturing
    case processing
    case speaking
    case error(String)

    var isActive: Bool {
        switch self {
        case .idle: return false
        default: return true
        }
    }
}

@MainActor
struct VoiceAssistantStateMachine {
    private(set) var phase: VoiceAssistantPhase = .idle
    private(set) var capturedText = ""
    private(set) var responseText = ""

    var isActive: Bool {
        phase != .idle
    }

    mutating func startCapturing(initialText: String) {
        guard phase == .idle else { return }
        phase = .capturing
        capturedText = initialText
        responseText = ""
    }

    mutating func appendText(_ text: String) {
        guard phase == .capturing else { return }
        if !capturedText.isEmpty && !text.isEmpty {
            capturedText += " "
        }
        capturedText += text
    }

    mutating func commitCapture() {
        guard phase == .capturing else { return }
        phase = .processing
    }

    mutating func receiveResponse(_ text: String) {
        guard phase == .processing else { return }
        responseText = text
        phase = .speaking
    }

    mutating func finishSpeaking() {
        guard phase == .speaking else { return }
        reset()
    }

    mutating func fail(message: String) {
        phase = .error(message)
    }

    mutating func reset() {
        phase = .idle
        capturedText = ""
        responseText = ""
    }
}
