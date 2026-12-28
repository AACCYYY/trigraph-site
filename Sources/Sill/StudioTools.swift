import Combine
import CoreMIDI
import Foundation

// Music-production helpers for the Studio page: tap tempo + delay times,
// note ↔ frequency, and live chord names from a MIDI keyboard. All local,
// no permissions.

// MARK: - Tempo

final class StudioTempo: ObservableObject {
    /// Current tempo — from tapping, ×2/÷2, or "Use this BPM" in the
    /// sample analyser. 120 until you set it.
    @Published var bpm: Double = 120
    /// How many taps the current reading is based on (0 = not tapped).
    @Published private(set) var tapCount = 0

    private var taps: [Date] = []

    /// Each tap: a pause of more than 2 s starts a fresh count. Tempo is
    /// the average of up to the last 8 intervals, so it settles quickly and
    /// one sloppy tap doesn't throw it.
    func tap(at time: Date = Date()) {
        if let last = taps.last, time.timeIntervalSince(last) > 2 { taps.removeAll() }
        taps.append(time)
        if taps.count > 9 { taps.removeFirst(taps.count - 9) }
        tapCount = taps.count
        guard taps.count >= 2, let first = taps.first, let last = taps.last else { return }
        let average = last.timeIntervalSince(first) / Double(taps.count - 1)
        guard average > 0 else { return }
        bpm = min(300, max(20, 60 / average))
    }

    func double() { bpm = min(300, bpm * 2); taps.removeAll(); tapCount = 0 }
    func halve() { bpm = max(20, bpm / 2); taps.removeAll(); tapCount = 0 }

    func set(_ value: Double) {
        bpm = min(300, max(20, value))
        taps.removeAll()
        tapCount = 0
    }

    /// (label, milliseconds) for the common note values at the current BPM:
    /// straight, dotted (×1.5) and triplet (×⅔).
    var delayTimes: [(label: String, ms: Double)] {
        let quarter = 60_000 / bpm
        return [
            ("1/4", quarter), ("1/8", quarter / 2), ("1/16", quarter / 4),
            ("1/4.", quarter * 1.5), ("1/8.", quarter * 0.75), ("1/8T", quarter / 3),
        ]
    }
}

// MARK: - Notes & frequencies

enum PitchMath {
    static let noteNames = ["C", "C#", "D", "Eb", "E", "F", "F#", "G", "Ab", "A", "Bb", "B"]

    /// MIDI note → frequency, A4 (MIDI 69) = 440 Hz.
    static func frequency(midi: Double) -> Double { 440 * pow(2, (midi - 69) / 12) }

    /// "C4" (MIDI 60), "60" (MIDI note number).
    static func noteName(midi: Int) -> String {
        noteNames[((midi % 12) + 12) % 12] + String(midi / 12 - 1)
    }

    /// Understands "A4", "c#3", "Bb2", "eb-1", or a frequency like "440" /
    /// "65.4hz" — and answers the other way round:
    /// "A4" → "440.00 Hz · MIDI 69", "65" → "C2 −11¢ · 65.41 Hz".
    static func convert(_ input: String) -> String? {
        let text = input.trimmingCharacters(in: .whitespaces).lowercased()
        guard !text.isEmpty else { return nil }

        if let midi = parseNote(text) {
            guard (0...127).contains(midi) else { return nil }
            return String(format: "%.2f Hz · MIDI %d", frequency(midi: Double(midi)), midi)
        }

        let number = text.replacingOccurrences(of: "hz", with: "").trimmingCharacters(in: .whitespaces)
        guard let hz = Double(number), hz >= 8, hz <= 20_000 else { return nil }
        let exact = 69 + 12 * log2(hz / 440)
        let nearest = Int(exact.rounded())
        let cents = Int(((exact - Double(nearest)) * 100).rounded())
        let centsText = cents == 0 ? "" : (cents > 0 ? " +\(cents)¢" : " −\(-cents)¢")
        return String(format: "%@%@ · %.2f Hz", noteName(midi: nearest), centsText, frequency(midi: Double(nearest)))
    }

    private static func parseNote(_ text: String) -> Int? {
        guard let regex = try? NSRegularExpression(pattern: #"^([a-g])([#b]?)(-?\d)$"#),
              let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: (text as NSString).length))
        else { return nil }
        let ns = text as NSString
        let letter = ns.substring(with: match.range(at: 1))
        let accidental = ns.substring(with: match.range(at: 2))
        guard let octave = Int(ns.substring(with: match.range(at: 3))) else { return nil }
        let base = ["c": 0, "d": 2, "e": 4, "f": 5, "g": 7, "a": 9, "b": 11][letter] ?? 0
        let shift = accidental == "#" ? 1 : (accidental == "b" ? -1 : 0)
        return (octave + 1) * 12 + base + shift
    }
}

// MARK: - Chord names

enum ChordNamer {
    /// (suffix, intervals from the root). Order = preference when several
    /// shapes fit the same root.
    private static let templates: [(String, Set<Int>)] = [
        ("", [0, 4, 7]), ("m", [0, 3, 7]), ("7", [0, 4, 7, 10]), ("maj7", [0, 4, 7, 11]),
        ("m7", [0, 3, 7, 10]), ("dim", [0, 3, 6]), ("aug", [0, 4, 8]), ("sus4", [0, 5, 7]),
        ("sus2", [0, 2, 7]), ("6", [0, 4, 7, 9]), ("m6", [0, 3, 7, 9]), ("m7b5", [0, 3, 6, 10]),
        ("dim7", [0, 3, 6, 9]), ("mMaj7", [0, 3, 7, 11]), ("7sus4", [0, 5, 7, 10]),
        ("add9", [0, 2, 4, 7]), ("madd9", [0, 2, 3, 7]), ("9", [0, 2, 4, 7, 10]),
        ("maj9", [0, 2, 4, 7, 11]), ("m9", [0, 2, 3, 7, 10]), ("11", [0, 2, 4, 5, 7, 10]),
        ("m11", [0, 2, 3, 5, 7, 10]), ("13", [0, 2, 4, 7, 9, 10]), ("7b9", [0, 1, 4, 7, 10]),
        ("7#9", [0, 3, 4, 7, 10]), ("maj7#11", [0, 4, 6, 7, 11]), ("6/9", [0, 2, 4, 7, 9]),
        // Common voicings without the 5th.
        ("7", [0, 4, 10]), ("maj7", [0, 4, 11]), ("m7", [0, 3, 10]), ("9", [0, 2, 4, 10]),
        ("m9", [0, 2, 3, 10]), ("maj9", [0, 2, 4, 11]),
        ("5", [0, 7]),
    ]

    private static let intervalNames = [1: "m2", 2: "M2", 3: "m3", 4: "M3", 5: "P4", 6: "tritone",
                                        7: "P5", 8: "m6", 9: "M6", 10: "m7", 11: "M7"]

    /// Held MIDI notes → "Cmaj7", "C/E", "C4" (one note), "C–E (M3)" (two
    /// notes), or nil if it isn't a recognisable chord (the caller then
    /// shows the note names). The bass note is tried as the root first, so
    /// inversions come out as slash chords.
    static func name(for notes: Set<Int>) -> String? {
        let sorted = notes.sorted()
        guard let lowest = sorted.first else { return nil }
        let names = PitchMath.noteNames
        let bass = lowest % 12
        let pitchClasses = Set(sorted.map { $0 % 12 })

        if sorted.count == 1 { return PitchMath.noteName(midi: lowest) }
        if pitchClasses.count == 1 { return "\(names[bass]) (octaves)" }

        let roots = [bass] + pitchClasses.sorted().filter { $0 != bass }
        for root in roots {
            let intervals = Set(pitchClasses.map { ($0 - root + 12) % 12 })
            if let match = templates.first(where: { $0.1 == intervals }) {
                let chord = names[root] + match.0
                return root == bass ? chord : "\(chord)/\(names[bass])"
            }
        }

        if pitchClasses.count == 2, let high = sorted.first(where: { $0 % 12 != bass }) {
            let interval = (high % 12 - bass + 12) % 12
            return "\(names[bass])–\(names[high % 12]) (\(intervalNames[interval] ?? ""))"
        }
        return nil
    }

    /// "C E G B" — the held notes, low to high, without repeats.
    static func noteList(for notes: Set<Int>) -> String {
        var seen = Set<Int>()
        return notes.sorted().compactMap { note -> String? in
            seen.insert(note % 12).inserted ? PitchMath.noteNames[note % 12] : nil
        }.joined(separator: " ")
    }
}

// MARK: - MIDI keyboard

/// Listens to every connected MIDI source (keyboards, pads, and FL Studio's
/// own MIDI outputs) via CoreMIDI and keeps track of which notes are held.
/// It only *listens* — it never sends anything, and it doesn't take the
/// device away from FL Studio; any number of apps can listen to the same
/// source. No permission needed.
final class MIDIChordMonitor: ObservableObject {
    @Published private(set) var heldNotes: Set<Int> = []
    /// The last chord played (stays after you let go), for the Studio page.
    @Published private(set) var lastChord: String?
    @Published private(set) var sourceCount = 0

    /// Called (on the main thread) whenever the held notes change.
    var onChange: ((Set<Int>) -> Void)?

    private var client = MIDIClientRef()
    private var port = MIDIPortRef()
    private var running = false

    func start() {
        guard !running else { return }
        let clientStatus = MIDIClientCreateWithBlock("Sill" as CFString, &client) { [weak self] notification in
            // A device was plugged in or removed: reconnect to everything.
            if notification.pointee.messageID == .msgSetupChanged {
                DispatchQueue.main.async { self?.connectAllSources() }
            }
        }
        guard clientStatus == noErr else {
            Log.debug("MIDI: client failed (\(clientStatus))")
            return
        }
        let portStatus = MIDIInputPortCreateWithBlock(client, "Sill input" as CFString, &port) { [weak self] packetList, _ in
            self?.handle(packetList)
        }
        guard portStatus == noErr else {
            Log.debug("MIDI: input port failed (\(portStatus))")
            MIDIClientDispose(client)
            return
        }
        running = true
        connectAllSources()
    }

    func stop() {
        guard running else { return }
        running = false
        MIDIPortDispose(port)
        MIDIClientDispose(client)
        heldNotes = []
    }

    private func connectAllSources() {
        guard running else { return }
        let count = MIDIGetNumberOfSources()
        for index in 0..<count {
            let source = MIDIGetSource(index)
            _ = MIDIPortConnectSource(port, source, nil)   // already-connected ones are harmless
        }
        sourceCount = count
    }

    /// Runs on CoreMIDI's own thread. Note on = status 0x9n with velocity
    /// > 0; note off = 0x8n, or 0x9n with velocity 0 (both are used).
    private func handle(_ packetList: UnsafePointer<MIDIPacketList>) {
        var ons: [Int] = []
        var offs: [Int] = []
        var packet = packetList.pointee.packet
        for _ in 0..<packetList.pointee.numPackets {
            let length = Int(packet.length)
            withUnsafeBytes(of: &packet.data) { raw in
                let bytes = raw.bindMemory(to: UInt8.self)
                var i = 0
                while i < min(length, bytes.count) {
                    let status = bytes[i]
                    let type = status & 0xF0
                    if (type == 0x90 || type == 0x80), i + 2 < length {
                        let note = Int(bytes[i + 1]), velocity = bytes[i + 2]
                        if type == 0x90 && velocity > 0 { ons.append(note) } else { offs.append(note) }
                        i += 3
                    } else if status >= 0x80 && status < 0xF0 {
                        // Other channel messages: 2 data bytes, except
                        // program change / channel pressure (1).
                        i += (type == 0xC0 || type == 0xD0) ? 2 : 3
                    } else {
                        i += 1
                    }
                }
            }
            packet = MIDIPacketNext(&packet).pointee
        }
        guard !ons.isEmpty || !offs.isEmpty else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            var notes = self.heldNotes
            offs.forEach { notes.remove($0) }
            ons.forEach { notes.insert($0) }
            self.heldNotes = notes
            if notes.count >= 2 || (notes.count == 1 && !ons.isEmpty) {
                self.lastChord = ChordNamer.name(for: notes) ?? ChordNamer.noteList(for: notes)
            }
            self.onChange?(notes)
        }
    }
}
