import AVFoundation
import Foundation

@MainActor
final class ProceduralAudio {
    enum Effect { case purr, chirp, landing }

    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!

    init() {
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)
    }

    func play(_ effect: Effect, volume: Double) {
        if !engine.isRunning {
            try? engine.start()
        }
        let buffer = makeBuffer(effect)
        player.volume = Float(max(0, min(1, volume)))
        player.stop()
        player.scheduleBuffer(buffer, at: nil, options: .interrupts)
        player.play()
    }

    private func makeBuffer(_ effect: Effect) -> AVAudioPCMBuffer {
        let duration: Double
        switch effect {
        case .purr: duration = 0.65
        case .chirp: duration = 0.32
        case .landing: duration = 0.16
        }
        let frames = AVAudioFrameCount(duration * format.sampleRate)
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames)!
        buffer.frameLength = frames
        let samples = buffer.floatChannelData![0]
        var noiseState: UInt64 = 0xA11CE

        for index in 0..<Int(frames) {
            let time = Double(index) / format.sampleRate
            let progress = time / duration
            let envelope = sin(.pi * min(1, progress))
            let value: Double
            switch effect {
            case .purr:
                let pulse = 0.55 + 0.45 * sin(2 * .pi * 25 * time)
                value = sin(2 * .pi * 72 * time) * pulse * envelope * 0.24
            case .chirp:
                let frequency = 520 + 760 * progress - 380 * progress * progress
                value = (sin(2 * .pi * frequency * time) + 0.25 * sin(2 * .pi * frequency * 2 * time)) * envelope * 0.23
            case .landing:
                noiseState = noiseState &* 6_364_136_223_846_793_005 &+ 1
                let noise = Double(Int64(bitPattern: noiseState)) / Double(Int64.max)
                value = (sin(2 * .pi * 92 * time) * 0.65 + noise * 0.25) * pow(1 - progress, 3) * 0.35
            }
            samples[index] = Float(value)
        }
        return buffer
    }
}
