import AppKit

/// Bundled .mp3 notification sounds shipped in Resources/Sounds (the soft marimbas).
/// These are the primary, selectable notification sounds; the synth voices below are a
/// fallback when no bundled sounds are present.
enum BundledSounds {
    /// Display names (file name without .mp3), natural-sorted so "Marimba 2" < "Marimba 10".
    static let names: [String] = {
        guard let dir = Bundle.main.resourceURL?.appendingPathComponent("Sounds"),
              let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
        else { return [] }
        return files.filter { $0.pathExtension.lowercased() == "mp3" }
            .map { $0.deletingPathExtension().lastPathComponent }
            .sorted { $0.compare($1, options: .numeric) == .orderedAscending }
    }()

    private static var cache: [String: NSSound] = [:]

    /// Play a bundled sound by display name. Returns false if there's no such file.
    @discardableResult
    static func play(_ name: String) -> Bool {
        guard let url = Bundle.main.url(forResource: name, withExtension: "mp3", subdirectory: "Sounds") else { return false }
        let s = cache[name] ?? NSSound(contentsOf: url, byReference: true)
        cache[name] = s
        s?.stop(); s?.play()
        return s != nil
    }
}

/// Our OWN soft notification chimes — synthesized at runtime, not macOS system
/// sounds. Each "voice" is a gentle bell-like tone (a fundamental plus a couple
/// of quiet harmonics, soft attack, long exponential decay) on a pentatonic note
/// so every workspace sounds distinct yet pleasant. No bundled audio, no
/// licensing, nothing Apple.
final class SoundSynth {
    static let shared = SoundSynth()

    /// Display names (what the picker shows) → each maps to a pentatonic scale
    /// degree + a tiny timbre variation. Order = default per workspace index.
    static let voices = ["Bloom", "Pebble", "Halo", "Dewdrop", "Ripple",
                         "Lumen", "Mist", "Glow", "Drift", "Aura"]

    private var cache: [String: NSSound] = [:]
    private let sampleRate = 44_100.0

    func play(_ voice: String) {
        let sound = cache[voice] ?? {
            let s = NSSound(data: makeWAV(for: voice)) ?? NSSound()
            cache[voice] = s
            return s
        }()
        sound.stop()
        sound.play()
    }

    // MARK: - Synthesis

    /// A soft two-note chime ("ding–ding" a gentle interval apart).
    private func makeWAV(for voice: String) -> Data {
        let idx = max(0, Self.voices.firstIndex(of: voice) ?? 0)
        // Major pentatonic degrees (semitones from C5), wrapping up an octave.
        let penta = [0, 2, 4, 7, 9, 12, 14, 16, 19, 21]
        let semitone = penta[idx % penta.count]
        let base = 523.25 * pow(2.0, Double(semitone) / 12.0)   // C5 = 523.25 Hz
        let second = base * 1.5                                 // a fifth up — consonant

        var samples = [Float]()
        appendBell(&samples, freq: base, start: 0.0, dur: 0.55, gain: 0.5)
        appendBell(&samples, freq: second, start: 0.13, dur: 0.55, gain: 0.42)
        return wav(from: samples)
    }

    /// Add a bell tone (fundamental + soft harmonics, gentle attack, exp. decay).
    private func appendBell(_ out: inout [Float], freq: Double, start: Double, dur: Double, gain: Float) {
        let startIdx = Int(start * sampleRate)
        let count = Int(dur * sampleRate)
        if out.count < startIdx + count { out.append(contentsOf: repeatElement(0, count: startIdx + count - out.count)) }
        for i in 0..<count {
            let t = Double(i) / sampleRate
            let attack = Float(min(1.0, t / 0.008))            // 8ms soft fade-in
            let decay = Float(exp(-t * 4.2))                   // smooth tail
            let env = attack * decay
            let w = sin(2 * .pi * freq * t)
                  + 0.5 * sin(2 * .pi * freq * 2 * t)          // octave harmonic, quieter
                  + 0.25 * sin(2 * .pi * freq * 3 * t)         // fifth-ish harmonic
            out[startIdx + i] += gain * env * Float(w) / 1.75
        }
    }

    /// Wrap mono float samples into a 16-bit PCM WAV container.
    private func wav(from samples: [Float]) -> Data {
        let sr = UInt32(sampleRate)
        let bytesPerSample: UInt32 = 2
        let dataSize = UInt32(samples.count) * bytesPerSample
        var d = Data()
        func u32(_ v: UInt32) { var x = v.littleEndian; d.append(Data(bytes: &x, count: 4)) }
        func u16(_ v: UInt16) { var x = v.littleEndian; d.append(Data(bytes: &x, count: 2)) }
        func ascii(_ s: String) { d.append(s.data(using: .ascii)!) }

        ascii("RIFF"); u32(36 + dataSize); ascii("WAVE")
        ascii("fmt "); u32(16); u16(1); u16(1)          // PCM, mono
        u32(sr); u32(sr * bytesPerSample); u16(UInt16(bytesPerSample)); u16(16)
        ascii("data"); u32(dataSize)
        for s in samples {
            let clamped = max(-1.0, min(1.0, s))
            u16(UInt16(bitPattern: Int16(clamped * 32_000)))
        }
        return d
    }
}
