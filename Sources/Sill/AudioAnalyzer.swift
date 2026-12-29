import AppKit
import AVFoundation
import SwiftUI

/// Measures an audio file: integrated loudness (LUFS), sample peak, tempo
/// and key. Runs entirely on the Mac.
///
/// - **Loudness** follows ITU-R BS.1770-4 / EBU R128 exactly: K-weighting
///   (two biquad filters, coefficients computed for the file's sample rate),
///   400 ms blocks with 75 % overlap, −70 LUFS absolute gate, −10 LU relative
///   gate. Checked against the EBU Tech 3341 reference cases (1 kHz sine at
///   −23 / −33 dBFS, and the two gating sequences) — all within ±0.1 LU.
/// - **Peak** is the highest sample value (sample peak, not true peak).
/// - **BPM** and **key** are estimates (the first 4 minutes are used): tempo
///   from how often the level jumps, key from which notes are strongest,
///   matched against major/minor key profiles. Relative keys (C major /
///   A minor) share the same notes and are easy to confuse, so both are
///   shown — they also share a Camelot number.
enum AudioAnalyzer {
    struct Result {
        let fileName: String
        let duration: Double
        let sampleRate: Double
        let channels: Int
        let lufs: Double?
        let peakDB: Double?
        let bpm: Double?
        let key: (name: String, relative: String, camelot: String)?
    }

    enum AnalysisError: LocalizedError {
        case unreadable, tooShort
        var errorDescription: String? {
            switch self {
            case .unreadable: return L("Couldn't read this audio file.")
            case .tooShort: return L("The file is too short to measure.")
            }
        }
    }

    static func analyze(_ url: URL, completion: @escaping (Swift.Result<Result, Error>) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let outcome = Swift.Result { try run(url) }
            DispatchQueue.main.async { completion(outcome) }
        }
    }

    // MARK: - One pass over the file

    private static func run(_ url: URL) throws -> Result {
        let file: AVAudioFile
        do { file = try AVAudioFile(forReading: url) } catch { throw AnalysisError.unreadable }
        let format = file.processingFormat            // Float32, one buffer per channel
        let sampleRate = format.sampleRate
        let channelCount = Int(format.channelCount)
        guard file.length > 0, sampleRate > 0, channelCount > 0 else { throw AnalysisError.unreadable }

        // Loudness state.
        let weights = channelWeights(channelCount)
        let (shelf, highPass) = kWeighting(sampleRate: sampleRate)
        var shelfStates = Array(repeating: BiquadState(), count: channelCount)
        var passStates = Array(repeating: BiquadState(), count: channelCount)
        let segmentLength = max(1, Int((sampleRate * 0.1).rounded()))
        var segmentPowers: [Double] = []
        var channelSums = Array(repeating: 0.0, count: channelCount)
        var segmentFill = 0

        // Peak.
        var peak: Float = 0

        // Mono copy at ~11 kHz for tempo and key (first 4 minutes).
        let factor = max(1, Int((sampleRate / 11_025).rounded()))
        let lowRate = sampleRate / Double(factor)
        let lowLimit = Int(lowRate * 240)
        var low: [Float] = []
        low.reserveCapacity(min(lowLimit, Int(Double(file.length) / Double(factor)) + 1))
        var lowAccumulator: Float = 0
        var lowCount = 0

        let capacity: AVAudioFrameCount = 65_536
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity) else {
            throw AnalysisError.unreadable
        }

        while file.framePosition < file.length {
            do { try file.read(into: buffer, frameCount: capacity) } catch { throw AnalysisError.unreadable }
            let frames = Int(buffer.frameLength)
            guard frames > 0, let data = buffer.floatChannelData else { break }

            for i in 0..<frames {
                var mono: Float = 0
                for c in 0..<channelCount {
                    let sample = data[c][i]
                    mono += sample
                    let magnitude = abs(sample)
                    if magnitude > peak { peak = magnitude }
                    if weights[c] > 0 {
                        let k = highPass.process(shelf.process(Double(sample), &shelfStates[c]), &passStates[c])
                        channelSums[c] += k * k
                    }
                }
                segmentFill += 1
                if segmentFill == segmentLength {
                    var power = 0.0
                    for c in 0..<channelCount { power += weights[c] * channelSums[c] / Double(segmentLength) }
                    segmentPowers.append(power)
                    for c in 0..<channelCount { channelSums[c] = 0 }
                    segmentFill = 0
                }
                if low.count < lowLimit {
                    lowAccumulator += mono / Float(channelCount)
                    lowCount += 1
                    if lowCount == factor {
                        low.append(lowAccumulator / Float(factor))
                        lowAccumulator = 0
                        lowCount = 0
                    }
                }
            }
        }

        guard segmentPowers.count >= 4 else { throw AnalysisError.tooShort }

        return Result(
            fileName: url.lastPathComponent,
            duration: Double(file.length) / sampleRate,
            sampleRate: sampleRate,
            channels: channelCount,
            lufs: integratedLoudness(segmentPowers),
            peakDB: peak > 0 ? 20 * log10(Double(peak)) : nil,
            bpm: estimateTempo(low, sampleRate: lowRate),
            key: estimateKey(low, sampleRate: lowRate))
    }

    // MARK: - Loudness (BS.1770-4)

    struct Biquad {
        let b0, b1, b2, a1, a2: Double
        func process(_ x: Double, _ s: inout BiquadState) -> Double {
            let y = b0 * x + b1 * s.x1 + b2 * s.x2 - a1 * s.y1 - a2 * s.y2
            s.x2 = s.x1; s.x1 = x; s.y2 = s.y1; s.y1 = y
            return y
        }
    }

    struct BiquadState { var x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0 }

    /// The two K-weighting stages for any sample rate (at 48 kHz these give
    /// exactly the coefficients printed in the BS.1770 standard).
    static func kWeighting(sampleRate fs: Double) -> (Biquad, Biquad) {
        // Stage 1: high shelf (+4 dB above ~1.7 kHz — the head's effect).
        var f0 = 1681.974450955533, q = 0.7071752369554196
        let gain = 3.999843853973347
        var k = tan(Double.pi * f0 / fs)
        let vh = pow(10, gain / 20), vb = pow(vh, 0.4996667741545416)
        var a0 = 1 + k / q + k * k
        let shelf = Biquad(b0: (vh + vb * k / q + k * k) / a0,
                           b1: 2 * (k * k - vh) / a0,
                           b2: (vh - vb * k / q + k * k) / a0,
                           a1: 2 * (k * k - 1) / a0,
                           a2: (1 - k / q + k * k) / a0)
        // Stage 2: high pass (~38 Hz, "RLB").
        f0 = 38.13547087602444; q = 0.5003270373238773
        k = tan(Double.pi * f0 / fs)
        a0 = 1 + k / q + k * k
        let highPass = Biquad(b0: 1, b1: -2, b2: 1,
                              a1: 2 * (k * k - 1) / a0,
                              a2: (1 - k / q + k * k) / a0)
        return (shelf, highPass)
    }

    /// BS.1770 channel weights: 1 for L, R, C; LFE (4th of 6) left out;
    /// 1.41 for surrounds.
    private static func channelWeights(_ count: Int) -> [Double] {
        guard count > 2 else { return Array(repeating: 1, count: count) }
        return (0..<count).map { index in
            if index < 3 { return 1 }
            if index == 3 && count == 6 { return 0 }
            return 1.41
        }
    }

    /// 100 ms segment powers → 400 ms blocks (75 % overlap) → gated mean.
    static func integratedLoudness(_ segments: [Double]) -> Double? {
        guard segments.count >= 4 else { return nil }
        var blocks: [Double] = []
        for i in 0...(segments.count - 4) {
            blocks.append((segments[i] + segments[i + 1] + segments[i + 2] + segments[i + 3]) / 4)
        }
        func loudness(_ power: Double) -> Double { power > 0 ? -0.691 + 10 * log10(power) : -.infinity }
        let aboveAbsolute = blocks.filter { loudness($0) > -70 }
        guard !aboveAbsolute.isEmpty else { return nil }
        let relativeGate = loudness(aboveAbsolute.reduce(0, +) / Double(aboveAbsolute.count)) - 10
        let gated = aboveAbsolute.filter { loudness($0) > relativeGate }
        guard !gated.isEmpty else { return nil }
        return loudness(gated.reduce(0, +) / Double(gated.count))
    }

    // MARK: - Tempo

    /// Onset strength = rises in loudness (full band + a <150 Hz "kick" band)
    /// at ~100 frames/s; the tempo is the strongest repetition between 60
    /// and 200 BPM, gently favouring ~120 to settle half/double ambiguity.
    static func estimateTempo(_ x: [Float], sampleRate: Double) -> Double? {
        guard Double(x.count) / sampleRate >= 8 else { return nil }
        let hop = max(1, Int((sampleRate / 100).rounded()))
        let fps = sampleRate / Double(hop)
        let frames = x.count / hop
        guard frames > 400 else { return nil }

        let alpha = Float(1 - exp(-2 * Double.pi * 150 / sampleRate))
        var lowState: Float = 0
        var fullEnergy = [Double](repeating: 0, count: frames)
        var lowEnergy = [Double](repeating: 0, count: frames)
        for f in 0..<frames {
            var full = 0.0, lowSum = 0.0
            for i in (f * hop)..<((f + 1) * hop) {
                let v = x[i]
                lowState += alpha * (v - lowState)
                full += Double(v * v)
                lowSum += Double(lowState * lowState)
            }
            fullEnergy[f] = full
            lowEnergy[f] = lowSum
        }
        func onsets(_ energy: [Double]) -> [Double] {
            var out = [Double](repeating: 0, count: energy.count)
            var previous = log(energy[0] + 1e-10)
            for i in 0..<energy.count {
                let current = log(energy[i] + 1e-10)
                out[i] = max(0, current - previous)
                previous = current
            }
            return out
        }
        let a = onsets(fullEnergy), b = onsets(lowEnergy)
        var onset = zip(a, b).map { $0 + $1 }
        let mean = onset.reduce(0, +) / Double(onset.count)
        onset = onset.map { $0 - mean }

        let minLag = Int(fps * 60 / 200), maxLag = Int(fps * 60 / 60)
        guard maxLag < onset.count - 1, minLag > 1 else { return nil }
        var scores: [Double] = []
        for lag in minLag...maxLag {
            var sum = 0.0
            for i in 0..<(onset.count - lag) { sum += onset[i] * onset[i + lag] }
            let bpm = 60 * fps / Double(lag)
            let preference = exp(-0.5 * pow(log2(bpm / 120), 2))
            scores.append(sum * preference)
        }
        guard let bestIndex = scores.indices.max(by: { scores[$0] < scores[$1] }), scores[bestIndex] > 0 else {
            return nil
        }
        var lag = Double(minLag + bestIndex)
        if bestIndex > 0 && bestIndex < scores.count - 1 {
            let y0 = scores[bestIndex - 1], y1 = scores[bestIndex], y2 = scores[bestIndex + 1]
            let denominator = y0 - 2 * y1 + y2
            if denominator != 0 { lag += 0.5 * (y0 - y2) / denominator }
        }
        return 60 * fps / lag
    }

    // MARK: - Key

    private static let majorProfile = [6.35, 2.23, 3.48, 2.33, 4.38, 4.09, 2.52, 5.19, 2.39, 3.66, 2.29, 2.88]
    private static let minorProfile = [6.33, 2.68, 3.52, 5.38, 2.60, 3.53, 2.54, 4.75, 3.98, 2.69, 3.34, 3.17]
    private static let majorNames = ["C", "Db", "D", "Eb", "E", "F", "F#", "G", "Ab", "A", "Bb", "B"]
    private static let minorNames = ["C", "C#", "D", "Eb", "E", "F", "F#", "G", "G#", "A", "Bb", "B"]

    /// Strength of each of the 12 notes (C2–B6, Goertzel filters on Hann
    /// windows of 8192 samples), each window counted equally, then the
    /// best-matching Krumhansl–Schmuckler key profile.
    static func estimateKey(_ x: [Float], sampleRate: Double) -> (name: String, relative: String, camelot: String)? {
        let n = 8192, hop = 4096
        guard x.count > n else { return nil }
        var window = [Double](repeating: 0, count: n)
        for i in 0..<n { window[i] = 0.5 - 0.5 * cos(2 * Double.pi * Double(i) / Double(n - 1)) }

        // Goertzel coefficient per note.
        let notes = Array(36..<96)
        let coefficients = notes.map { midi -> Double in
            2 * cos(2 * Double.pi * (440 * pow(2, Double(midi - 69) / 12)) / sampleRate)
        }

        var chroma = [Double](repeating: 0, count: 12)
        var frame = [Double](repeating: 0, count: n)
        var start = 0, used = 0
        while start + n <= x.count && used < 90 {
            for i in 0..<n { frame[i] = Double(x[start + i]) * window[i] }
            var local = [Double](repeating: 0, count: 12)
            for (index, midi) in notes.enumerated() {
                let k = coefficients[index]
                var s1 = 0.0, s2 = 0.0
                for v in frame {
                    let s0 = v + k * s1 - s2
                    s2 = s1; s1 = s0
                }
                let power = s1 * s1 + s2 * s2 - k * s1 * s2
                local[midi % 12] += power > 0 ? power.squareRoot() : 0
            }
            if let top = local.max(), top > 0 {
                for i in 0..<12 { chroma[i] += local[i] / top }
            }
            start += hop
            used += 1
        }
        guard used > 0 else { return nil }

        var best: (score: Double, root: Int, minor: Bool) = (-2, 0, false)
        for root in 0..<12 {
            for minor in [false, true] {
                let profile = minor ? minorProfile : majorProfile
                let rotated = (0..<12).map { profile[($0 - root + 12) % 12] }
                let score = correlation(chroma, rotated)
                if score > best.score { best = (score, root, minor) }
            }
        }
        let root = best.root
        if best.minor {
            let relativeRoot = (root + 3) % 12
            return (L("%@ minor", minorNames[root]), L("%@ major", majorNames[relativeRoot]), "\(camelotNumber(major: relativeRoot))A")
        } else {
            let relativeRoot = (root + 9) % 12
            return (L("%@ major", majorNames[root]), L("%@ minor", minorNames[relativeRoot]), "\(camelotNumber(major: root))B")
        }
    }

    /// Camelot wheel number of a major key (C = 8, G = 9, … ); its relative
    /// minor shares the number with "A" instead of "B".
    private static func camelotNumber(major pitchClass: Int) -> Int {
        let n = (7 * pitchClass + 8) % 12
        return n == 0 ? 12 : n
    }

    private static func correlation(_ a: [Double], _ b: [Double]) -> Double {
        let n = Double(a.count)
        let meanA = a.reduce(0, +) / n, meanB = b.reduce(0, +) / n
        var numerator = 0.0, varA = 0.0, varB = 0.0
        for i in 0..<a.count {
            let da = a[i] - meanA, db = b[i] - meanB
            numerator += da * db; varA += da * da; varB += db * db
        }
        let denominator = (varA * varB).squareRoot()
        return denominator > 0 ? numerator / denominator : 0
    }
}

// MARK: - Results window

/// A small standard window showing the measurements, with Copy and "Use
/// this BPM" (sends it to the Studio page's tempo).
final class AnalysisWindow {
    static let shared = AnalysisWindow()
    private var window: NSWindow?

    func show(_ result: AudioAnalyzer.Result, onUseBPM: @escaping (Double) -> Void) {
        NSApp.activate(ignoringOtherApps: true)
        let view = AnalysisResultView(result: result, onUseBPM: onUseBPM)
        if let window {
            window.contentView = NSHostingView(rootView: view)
            window.title = result.fileName
            window.makeKeyAndOrderFront(nil)
            return
        }
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 340, height: 300),
                              styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = result.fileName
        window.contentView = NSHostingView(rootView: view)
        window.isReleasedWhenClosed = false
        window.center()
        window.makeKeyAndOrderFront(nil)
        self.window = window
    }
}

private struct AnalysisResultView: View {
    let result: AudioAnalyzer.Result
    let onUseBPM: (Double) -> Void
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(result.fileName)
                .font(.headline)
                .lineLimit(1)
                .truncationMode(.middle)
            Text(detailLine)
                .font(.caption)
                .foregroundStyle(.secondary)

            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 8) {
                GridRow {
                    label("Loudness")
                    value(result.lufs.map { String(format: "%.1f LUFS", $0) } ?? "—")
                }
                GridRow {
                    label("Peak")
                    value(result.peakDB.map { String(format: "%.1f dBFS", $0) } ?? "—")
                }
                GridRow {
                    label("Tempo")
                    value(tempoText)
                }
                GridRow {
                    label("Key")
                    value(result.key.map { "\($0.name)  ·  \($0.camelot)" } ?? "—")
                }
                if let key = result.key {
                    GridRow {
                        Text("")
                        Text(L("or its relative, %@ — same notes", key.relative))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Text("Loudness is integrated LUFS (ITU-R BS.1770 / EBU R128) — streaming services normalise to about −14. Peak is the highest sample. Tempo and key are estimates.")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack {
                if let bpm = result.bpm {
                    Button(L("Use %ld BPM in Studio", Int(bpm.rounded()))) { onUseBPM(bpm) }
                }
                Spacer()
                Button(copied ? L("Copied") : L("Copy")) {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(summary, forType: .string)
                    copied = true
                }
            }
        }
        .padding(20)
        .frame(width: 340)
    }

    private var detailLine: String {
        let minutes = Int(result.duration) / 60, seconds = Int(result.duration) % 60
        let channels = result.channels == 1 ? "mono" : result.channels == 2 ? "stereo" : L("%ld channels", result.channels)
        return String(format: "%ld:%02ld · %.1f kHz · %@", minutes, seconds, result.sampleRate / 1000, channels)
    }

    private var tempoText: String {
        guard let bpm = result.bpm else { return "—" }
        let main = String(format: "%.1f BPM", bpm)
        // Half/double-time is the classic tempo mix-up; say so near the edges.
        if bpm < 95 { return main + L("  (or %.0f)", bpm * 2) }
        if bpm > 150 { return main + L("  (or %.0f)", bpm / 2) }
        return main
    }

    private var summary: String {
        var lines = [result.fileName]
        if let lufs = result.lufs { lines.append(String(format: L("Loudness") + ": %.1f LUFS", lufs)) }
        if let peak = result.peakDB { lines.append(String(format: L("Peak") + ": %.1f dBFS", peak)) }
        if result.bpm != nil { lines.append(L("Tempo") + ": " + tempoText) }
        if let key = result.key { lines.append(L("Key: %@ (%@), relative %@", key.name, key.camelot, key.relative)) }
        return lines.joined(separator: "\n")
    }

    private func label(_ text: String) -> some View {
        Text(L(text)).foregroundStyle(.secondary)
    }

    private func value(_ text: String) -> some View {
        Text(text).font(.system(.body, design: .rounded).weight(.semibold)).textSelection(.enabled)
    }
}
