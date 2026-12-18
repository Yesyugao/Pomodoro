import AVFoundation
import Foundation

/// Plays a short, synthesized two-note chime when a session ends.
/// The audio is generated in memory so the app needs no bundled sound asset.
@MainActor
final class CompletionChime {
    static let shared = CompletionChime()

    private var player: AVAudioPlayer?

    private init() {}

    func play() {
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setCategory(.playback, options: [.mixWithOthers])
        #endif

        guard let data = Self.makeChimeData() else { return }
        do {
            let player = try AVAudioPlayer(data: data)
            player.volume = 0.7
            player.prepareToPlay()
            player.play()
            self.player = player
        } catch {
            // A failed chime must never interrupt the timer flow.
        }
    }

    private static func makeChimeData() -> Data? {
        let sampleRate = 44_100.0
        let duration = 1.35
        let frameCount = Int(sampleRate * duration)
        let notes: [(frequency: Double, start: Double, length: Double, gain: Double)] = [
            (880.00, 0.00, 0.85, 0.55),   // A5
            (1318.51, 0.18, 1.00, 0.45),  // E6
            (1760.00, 0.18, 0.70, 0.10)   // soft A6 shimmer
        ]

        var samples = [Int16](repeating: 0, count: frameCount)
        for frame in 0..<frameCount {
            let time = Double(frame) / sampleRate
            var value = 0.0
            for note in notes {
                let local = time - note.start
                guard local >= 0, local < note.length else { continue }
                let attack = min(1, local / 0.012)
                let decay = exp(-local * 4.2)
                let release = min(1, max(0, (note.length - local) / 0.05))
                let envelope = attack * decay * release
                let fundamental = sin(2 * .pi * note.frequency * local)
                let overtone = sin(2 * .pi * note.frequency * 2 * local) * 0.18
                value += (fundamental + overtone) * envelope * note.gain
            }
            let tailFade = min(1, max(0, (duration - time) / 0.06))
            let clamped = max(-1, min(1, value * tailFade))
            samples[frame] = Int16(clamped * Double(Int16.max) * 0.8)
        }

        let byteCount = samples.count * MemoryLayout<Int16>.size
        var data = Data(capacity: 44 + byteCount)
        data.append(contentsOf: Array("RIFF".utf8))
        appendLittleEndian(UInt32(36 + byteCount), to: &data)
        data.append(contentsOf: Array("WAVE".utf8))
        data.append(contentsOf: Array("fmt ".utf8))
        appendLittleEndian(UInt32(16), to: &data)                        // fmt chunk size
        appendLittleEndian(UInt16(1), to: &data)                         // PCM
        appendLittleEndian(UInt16(1), to: &data)                         // mono
        appendLittleEndian(UInt32(sampleRate), to: &data)                // sample rate
        appendLittleEndian(UInt32(sampleRate) * 2, to: &data)            // byte rate
        appendLittleEndian(UInt16(2), to: &data)                         // block align
        appendLittleEndian(UInt16(16), to: &data)                        // bits per sample
        data.append(contentsOf: Array("data".utf8))
        appendLittleEndian(UInt32(byteCount), to: &data)
        samples.withUnsafeBytes { data.append(contentsOf: $0) }
        return data
    }

    private static func appendLittleEndian<T: FixedWidthInteger>(_ value: T, to data: inout Data) {
        var littleEndian = value.littleEndian
        withUnsafeBytes(of: &littleEndian) { data.append(contentsOf: $0) }
    }
}
