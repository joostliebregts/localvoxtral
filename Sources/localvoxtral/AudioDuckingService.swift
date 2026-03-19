import AudioToolbox
import CoreAudio
import Foundation
import os

/// Smoothly ducks system audio output volume when dictation starts
/// and restores it when dictation stops. Uses CoreAudio to control
/// the default output device volume with a configurable fade.
final class AudioDuckingService: @unchecked Sendable {
    private let lock = NSLock()
    private var _originalVolume: Float?
    private var _fadeTask: Task<Void, Never>?

    private static let fadeSteps = 10
    private static let fadeStepDuration: TimeInterval = 0.03  // 300ms total fade

    /// Duck the system volume to the target level (0.0–1.0).
    /// The fade is smooth over ~300ms.
    func duck(to targetFraction: Float) {
        lock.lock()
        _fadeTask?.cancel()

        guard let deviceID = defaultOutputDeviceID(),
              let currentVolume = getVolume(deviceID: deviceID)
        else {
            lock.unlock()
            return
        }

        // Only store original volume on first duck (avoid overwriting during re-duck)
        if _originalVolume == nil {
            _originalVolume = currentVolume
        }

        let targetVolume = currentVolume * max(0.0, min(1.0, targetFraction))
        let startVolume = currentVolume
        lock.unlock()

        let task = Task.detached { [weak self] in
            guard let self else { return }
            await self.fadeVolume(
                deviceID: deviceID,
                from: startVolume,
                to: targetVolume
            )
        }

        lock.lock()
        _fadeTask = task
        lock.unlock()
    }

    /// Restore the system volume to its pre-duck level with a smooth fade.
    func unduck() {
        lock.lock()
        _fadeTask?.cancel()

        guard let originalVolume = _originalVolume,
              let deviceID = defaultOutputDeviceID()
        else {
            lock.unlock()
            return
        }

        let currentVolume = getVolume(deviceID: deviceID) ?? originalVolume
        _originalVolume = nil
        lock.unlock()

        let task = Task.detached { [weak self] in
            guard let self else { return }
            await self.fadeVolume(
                deviceID: deviceID,
                from: currentVolume,
                to: originalVolume
            )
        }

        lock.lock()
        _fadeTask = task
        lock.unlock()
    }

    /// Cancel any in-progress fade without changing volume.
    func cancelFade() {
        lock.lock()
        _fadeTask?.cancel()
        _fadeTask = nil
        lock.unlock()
    }

    // MARK: - Private

    private func fadeVolume(
        deviceID: AudioDeviceID,
        from startVolume: Float,
        to endVolume: Float
    ) async {
        let steps = Self.fadeSteps
        let stepDuration = Self.fadeStepDuration

        for step in 1...steps {
            guard !Task.isCancelled else { return }

            let progress = Float(step) / Float(steps)
            // Ease-in-out curve for smooth perceptual fade
            let easedProgress = progress * progress * (3.0 - 2.0 * progress)
            let volume = startVolume + (endVolume - startVolume) * easedProgress

            setVolume(deviceID: deviceID, volume: volume)
            try? await Task.sleep(for: .seconds(stepDuration))
        }

        // Ensure we land exactly on the target
        if !Task.isCancelled {
            setVolume(deviceID: deviceID, volume: endVolume)
        }
    }

    private func defaultOutputDeviceID() -> AudioDeviceID? {
        var deviceID = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        let status = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0, nil,
            &size,
            &deviceID
        )

        guard status == noErr, deviceID != kAudioObjectUnknown else { return nil }
        return deviceID
    }

    private func getVolume(deviceID: AudioDeviceID) -> Float? {
        var volume: Float32 = 0
        var size = UInt32(MemoryLayout<Float32>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioObjectPropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )

        let status = AudioObjectGetPropertyData(
            deviceID,
            &address,
            0, nil,
            &size,
            &volume
        )

        guard status == noErr else { return nil }
        return volume
    }

    private func setVolume(deviceID: AudioDeviceID, volume: Float) {
        var mutableVolume = max(0.0, min(1.0, volume))
        let size = UInt32(MemoryLayout<Float32>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioObjectPropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )

        AudioObjectSetPropertyData(
            deviceID,
            &address,
            0, nil,
            size,
            &mutableVolume
        )
    }
}
