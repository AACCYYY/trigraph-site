import CoreAudio
import Foundation

/// Enumerates and switches the system's default audio OUTPUT device — the
/// same CoreAudio surface `SystemVolume` already uses, but a distinct
/// concern (which device is default) rather than volume level on whichever
/// device already is.
enum AudioDevices {
    struct Device: Identifiable, Equatable {
        let id: AudioDeviceID
        let name: String
    }

    /// All devices exposing at least one output channel — filters out
    /// input-only devices (most built-in and USB microphones).
    static func outputDevices() -> [Device] {
        guard let ids = allDeviceIDs() else { return [] }
        return ids.compactMap { id in
            guard hasOutputChannels(id), let name = deviceName(id) else { return nil }
            return Device(id: id, name: name)
        }
    }

    static var currentOutputDevice: Device? {
        guard let id = defaultOutputDeviceID(), let name = deviceName(id) else { return nil }
        return Device(id: id, name: name)
    }

    static func setDefaultOutput(_ device: Device) {
        var deviceID = device.id
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        AudioObjectSetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil,
                                   UInt32(MemoryLayout<AudioDeviceID>.size), &deviceID)
    }

    // MARK: - CoreAudio plumbing

    private static func allDeviceIDs() -> [AudioDeviceID]? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size) == noErr,
              size > 0 else { return nil }

        let count = Int(size) / MemoryLayout<AudioDeviceID>.size
        var ids = [AudioDeviceID](repeating: 0, count: count)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &ids) == noErr
        else { return nil }
        return ids
    }

    /// Sums channel counts across the device's output stream buffers — the
    /// standard, long-established pattern for this (unchanged since Core
    /// Audio's earliest days; verified against a canonical C reference
    /// before writing this Swift version, since AudioBufferList's raw memory
    /// layout is an easy place to get subtly wrong).
    private static func hasOutputChannels(_ device: AudioDeviceID) -> Bool {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreamConfiguration,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(device, &address, 0, nil, &size) == noErr, size > 0 else {
            return false
        }

        let listPointer = UnsafeMutableRawPointer.allocate(byteCount: Int(size),
                                                            alignment: MemoryLayout<AudioBufferList>.alignment)
        defer { listPointer.deallocate() }
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, listPointer) == noErr else {
            return false
        }

        let bufferList = UnsafeMutableAudioBufferListPointer(
            listPointer.assumingMemoryBound(to: AudioBufferList.self)
        )
        return bufferList.contains { $0.mNumberChannels > 0 }
    }

    /// CFString-typed CoreAudio properties come back through an `Unmanaged`
    /// out-parameter, not a plain `CFString` — retrieving them into a bare
    /// `CFString` var skips the retain CoreAudio expects the caller to take,
    /// which is the standard way this specific API gets misused.
    private static func deviceName(_ device: AudioDeviceID) -> String? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyDeviceNameCFString,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var name: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        let status = withUnsafeMutablePointer(to: &name) { pointer -> OSStatus in
            AudioObjectGetPropertyData(device, &address, 0, nil, &size, pointer)
        }
        guard status == noErr, let unmanaged = name else { return nil }
        return unmanaged.takeRetainedValue() as String
    }

    private static func defaultOutputDeviceID() -> AudioDeviceID? {
        var deviceID = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &deviceID)
        return status == noErr && deviceID != 0 ? deviceID : nil
    }
}
