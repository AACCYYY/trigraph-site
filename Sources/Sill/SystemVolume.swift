import CoreAudio
import Foundation

/// Watches the system output volume via CoreAudio's public property-listener
/// API and reports changes as they happen — the same "listen to system
/// changes instead of grabbing full keyboard access" approach real
/// Dynamic-Island-style notch apps use for their volume HUD. No private
/// frameworks, no Input Monitoring permission, no capturing the physical
/// F10/F11/F12 keys directly: CoreAudio already knows whenever anything (a
/// hardware key, another app, System Settings, an AirPlay remote) changes the
/// level, and this just asks to be told.
///
/// Brightness has no equivalent here. On Apple Silicon, reading the internal
/// display's brightness only works through the private `DisplayServices`
/// framework — the same category of private, entitlement-fragile API that
/// already broke MediaRemote for every third-party app in macOS 15.4. This
/// app avoids that bet everywhere else, so it avoids it here too. Volume only.
final class SystemVolume {
    struct Reading: Equatable {
        var value: Float   // 0...1
        var muted: Bool
    }

    /// Called on the MAIN thread with every change. CoreAudio's listener
    /// blocks are dispatched to whatever queue you register them on — this
    /// class registers on `.main`, so callers never have to remember to hop
    /// threads themselves before touching UI state.
    var onChange: ((Reading) -> Void)?

    private var device: AudioDeviceID?
    private var volumeAddress: AudioObjectPropertyAddress?
    private var muteAddress = AudioObjectPropertyAddress(
        mSelector: kAudioDevicePropertyMute,
        mScope: kAudioDevicePropertyScopeOutput,
        mElement: kAudioObjectPropertyElementMain
    )
    private var defaultDeviceAddress = AudioObjectPropertyAddress(
        mSelector: kAudioHardwarePropertyDefaultOutputDevice,
        mScope: kAudioObjectPropertyScopeGlobal,
        mElement: kAudioObjectPropertyElementMain
    )

    func start() {
        attachToCurrentDevice()
        // The default output device itself can change — plugging in
        // headphones, connecting an AirPlay speaker, a USB DAC coming online —
        // so re-attach the volume/mute listeners to whatever's new whenever
        // that happens.
        AudioObjectAddPropertyListenerBlock(
            AudioObjectID(kAudioObjectSystemObject), &defaultDeviceAddress, DispatchQueue.main
        ) { [weak self] _, _ in
            self?.attachToCurrentDevice()
        }
    }

    func currentReading() -> Reading? {
        guard let device, let volumeAddress else { return nil }
        return Reading(value: Self.volume(device, volumeAddress) ?? 0,
                       muted: Self.isMuted(device, &muteAddress))
    }

    // MARK: - Device attach

    private func attachToCurrentDevice() {
        guard let newDevice = Self.defaultOutputDevice() else { return }
        device = newDevice

        guard let address = Self.volumeAddress(for: newDevice) else {
            // This output device has no scalar volume control at all — some
            // HDMI/DisplayPort and aggregate devices don't. Reading and
            // observing both just silently produce nothing; no crash, no HUD.
            volumeAddress = nil
            return
        }
        volumeAddress = address

        // Deliberately never removed. CoreAudio's removal API requires the
        // exact same block reference used to add the listener, so unregistering
        // correctly means keeping every historical block around to match
        // against — real complexity for a leak that, in practice, tops out at
        // a handful of harmless extra callbacks over a whole session (device
        // switches are rare, and a stale listener on an old device just
        // reports the current device's reading again when it fires).
        var mutableVolumeAddress = address
        AudioObjectAddPropertyListenerBlock(newDevice, &mutableVolumeAddress, DispatchQueue.main) { [weak self] _, _ in
            self?.reportChange()
        }
        AudioObjectAddPropertyListenerBlock(newDevice, &muteAddress, DispatchQueue.main) { [weak self] _, _ in
            self?.reportChange()
        }
    }

    private func reportChange() {
        guard let reading = currentReading() else { return }
        onChange?(reading)
    }

    // MARK: - CoreAudio plumbing

    private static func defaultOutputDevice() -> AudioDeviceID? {
        var deviceID = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let status = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &deviceID
        )
        return status == noErr && deviceID != 0 ? deviceID : nil
    }

    /// Master element first, then channel 1 (left) — some audio interfaces
    /// only expose per-channel volume, not a combined master control.
    private static func volumeAddress(for device: AudioDeviceID) -> AudioObjectPropertyAddress? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyVolumeScalar,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectHasProperty(device, &address) { return address }
        address.mElement = 1
        if AudioObjectHasProperty(device, &address) { return address }
        return nil
    }

    private static func volume(_ device: AudioDeviceID, _ address: AudioObjectPropertyAddress) -> Float? {
        var value = Float32(0)
        var size = UInt32(MemoryLayout<Float32>.size)
        var mutableAddress = address
        let status = AudioObjectGetPropertyData(device, &mutableAddress, 0, nil, &size, &value)
        return status == noErr ? value : nil
    }

    private static func isMuted(_ device: AudioDeviceID, _ address: inout AudioObjectPropertyAddress) -> Bool {
        guard AudioObjectHasProperty(device, &address) else { return false }
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        let status = AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value)
        return status == noErr && value != 0
    }
}
