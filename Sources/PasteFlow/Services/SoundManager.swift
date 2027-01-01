import AVFoundation
import Foundation

public final class SoundManager {
    public static let shared = SoundManager()

    private var copyPlayer: AVAudioPlayer?
    private var pastePlayer: AVAudioPlayer?

    private init() {
        // Synthesize crisp, subtle tactile macOS-style click tones in memory (clean-room, zero external files)
        let copyWav = Self.synthesizeTone(
            startFreq: 880,
            endFreq: 1240,
            duration: 0.055,
            volume: 0.16
        )
        let pasteWav = Self.synthesizeTone(
            startFreq: 1120,
            endFreq: 740,
            duration: 0.065,
            volume: 0.18
        )
        copyPlayer = try? AVAudioPlayer(data: copyWav)
        copyPlayer?.prepareToPlay()
        pastePlayer = try? AVAudioPlayer(data: pasteWav)
        pastePlayer?.prepareToPlay()
    }

    public func playCopy() {
        DispatchQueue.main.async { [weak self] in
            guard let player = self?.copyPlayer else { return }
            player.currentTime = 0
            player.play()
        }
    }

    public func playPaste() {
        DispatchQueue.main.async { [weak self] in
            guard let player = self?.pastePlayer else { return }
            player.currentTime = 0
            player.play()
        }
    }

    private static func synthesizeTone(
        startFreq: Double,
        endFreq: Double,
        duration: Double,
        volume: Double,
        sampleRate: Int = 44100
    ) -> Data {
        let numSamples = Int(Double(sampleRate) * duration)
        var pcm = Data(capacity: numSamples * 2)

        for i in 0..<numSamples {
            let t = Double(i) / Double(sampleRate)
            let progress = Double(i) / Double(max(numSamples - 1, 1))
            // Smooth attack (3ms) + exponential decay for soft tactile click
            let attack = min(1.0, t / 0.003)
            let decay = pow(1.0 - progress, 2.2)
            let env = attack * decay

            let freq = startFreq + (endFreq - startFreq) * progress
            let fundamental = sin(2.0 * .pi * freq * t)
            let harmonic = 0.25 * sin(2.0 * .pi * freq * 2.0 * t)
            let sample = max(-1.0, min(1.0, (fundamental + harmonic) * env * volume))
            var intSample = Int16(sample * Double(Int16.max)).littleEndian
            pcm.append(Data(bytes: &intSample, count: 2))
        }

        // Wrap in standard 16-bit mono PCM WAV header
        var wav = Data()
        let byteRate = UInt32(sampleRate * 2)
        let dataSize = UInt32(pcm.count)
        let chunkSize = UInt32(36 + pcm.count)

        wav.append("RIFF".data(using: .ascii)!)
        wav.append(withUnsafeBytes(of: chunkSize.littleEndian) { Data($0) })
        wav.append("WAVE".data(using: .ascii)!)
        wav.append("fmt ".data(using: .ascii)!)
        wav.append(withUnsafeBytes(of: UInt32(16).littleEndian) { Data($0) })
        wav.append(withUnsafeBytes(of: UInt16(1).littleEndian) { Data($0) }) // PCM
        wav.append(withUnsafeBytes(of: UInt16(1).littleEndian) { Data($0) }) // Mono
        wav.append(withUnsafeBytes(of: UInt32(sampleRate).littleEndian) { Data($0) })
        wav.append(withUnsafeBytes(of: byteRate.littleEndian) { Data($0) })
        wav.append(withUnsafeBytes(of: UInt16(2).littleEndian) { Data($0) }) // BlockAlign
        wav.append(withUnsafeBytes(of: UInt16(16).littleEndian) { Data($0) }) // BitsPerSample
        wav.append("data".data(using: .ascii)!)
        wav.append(withUnsafeBytes(of: dataSize.littleEndian) { Data($0) })
        wav.append(pcm)
        return wav
    }
}
