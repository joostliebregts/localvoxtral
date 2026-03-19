import AppKit
import AudioToolbox
import CoreAudio
import Foundation
import os

/// Ducks audio when dictation starts and restores when it stops.
///
/// Uses a multi-strategy approach since not all audio output devices
/// support software volume control (e.g. HDMI/DisplayPort monitors):
///
/// 1. Try CoreAudio VirtualMainVolume (headphones, built-in speakers)
/// 2. Fall back to pausing common music apps (Spotify, Music) via NSAppleScript
/// 3. Resume paused apps on unduck
final class AudioDuckingService: @unchecked Sendable {
    private let lock = NSLock()
    private var _originalVolume: Float?
    private var _fadeTask: Task<Void, Never>?
    private var _pausedApps: [String] = []
    private var _volumeControlAvailable = false

    private static let fadeSteps = 10
    private static let fadeStepDuration: TimeInterval = 0.03

    private static let musicApps: [(name: String, pause: String, resume: String, state: String)] = [
        ("Spotify",
         "tell application \"Spotify\" to pause",
         "tell application \"Spotify\" to play",
         "tell application \"Spotify\" to player state as string"),
        ("Music",
         "tell application \"Music\" to pause",
         "tell application \"Music\" to play",
         "tell application \"Music\" to player state as string"),
    ]

    /// Duck audio to the target level, or pause music apps if volume control unavailable.
    func duck(to targetFraction: Float) {
        lock.lock()
        _fadeTask?.cancel()
        _pausedApps = []
        _volumeControlAvailable = false

        if let deviceID = defaultOutputDeviceID(),
           let currentVolume = getVolume(deviceID: deviceID)
        {
            // Volume control works — use smooth fade
            _volumeControlAvailable = true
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
        } else {
            // No volume control (HDMI/DP) — pause music apps instead
            lock.unlock()
            pauseRunningMusicApps()
        }
    }

    /// Restore volume or resume paused music apps.
    func unduck() {
        lock.lock()
        _fadeTask?.cancel()

        if _volumeControlAvailable, let originalVolume = _originalVolume,
           let deviceID = defaultOutputDeviceID()
        {
            let currentVolume = getVolume(deviceID: deviceID) ?? originalVolume
            _originalVolume = nil
            _volumeControlAvailable = false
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
        } else {
            _originalVolume = nil
            _volumeControlAvailable = false
            let appsToResume = _pausedApps
            _pausedApps = []
            lock.unlock()
            resumeMusicApps(appsToResume)
        }
    }

    func cancelFade() {
        lock.lock()
        _fadeTask?.cancel()
        _fadeTask = nil
        lock.unlock()
    }

    // MARK: - Music App Control

    private func pauseRunningMusicApps() {
        for app in Self.musicApps {
            guard isAppRunning(app.name) else { continue }

            if let state = runAppleScript(app.state),
               state.lowercased().contains("playing")
            {
                _ = runAppleScript(app.pause)
                lock.lock()
                _pausedApps.append(app.name)
                lock.unlock()
            }
        }
    }

    private func resumeMusicApps(_ apps: [String]) {
        for appName in apps {
            guard let app = Self.musicApps.first(where: { $0.name == appName }) else {
                continue
            }
            guard isAppRunning(appName) else { continue }
            _ = runAppleScript(app.resume)
        }
    }

    private func isAppRunning(_ name: String) -> Bool {
        NSWorkspace.shared.runningApplications.contains { app in
            app.localizedName == name && !app.isTerminated
        }
    }

    private func runAppleScript(_ source: String) -> String? {
        let script = NSAppleScript(source: source)
        var error: NSDictionary?
        let result = script?.executeAndReturnError(&error)
        return result?.stringValue
    }

    // MARK: - Volume Fade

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
            let easedProgress = progress * progress * (3.0 - 2.0 * progress)
            let volume = startVolume + (endVolume - startVolume) * easedProgress

            setVolume(deviceID: deviceID, volume: volume)
            try? await Task.sleep(for: .seconds(stepDuration))
        }

        if !Task.isCancelled {
            setVolume(deviceID: deviceID, volume: endVolume)
        }
    }

    // MARK: - CoreAudio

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
            &address, 0, nil, &size, &deviceID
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
            deviceID, &address, 0, nil, &size, &volume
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
            deviceID, &address, 0, nil, size, &mutableVolume
        )
    }
}
