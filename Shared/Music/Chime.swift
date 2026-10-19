import AVFoundation
import Foundation

/// Short generated tones for the end-of-phase countdown. Works on macOS, iOS, and watchOS,
/// mixes with whatever music is playing, and needs no sound files.
@MainActor
final class Chime {
    static let shared = Chime()

    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private var format: AVAudioFormat?
    private var tick: AVAudioPCMBuffer?
    private var finalDing: AVAudioPCMBuffer?
    private var ready = false

    private func prepare() {
        guard !ready else { return }
        #if os(iOS) || os(watchOS)
        // Play even when the ring/silent switch is on, without pausing other audio.
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [.mixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
        #endif
        let sampleRate = engine.outputNode.outputFormat(forBus: 0).sampleRate
        guard let fmt = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1) else { return }
        format = fmt
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: fmt)
        tick = Self.tone(frequency: 880, seconds: 0.09, gain: 0.25, format: fmt)
        finalDing = Self.tone(frequency: 1320, seconds: 0.35, gain: 0.35, format: fmt)
        ready = true
    }

    /// One countdown tick; `secondsLeft == 1` plays the brighter final ding.
    func countdown(secondsLeft: Int) {
        prepare()
        guard ready, let buffer = secondsLeft <= 1 ? finalDing : tick else { return }
        if !engine.isRunning { try? engine.start() }
        if !player.isPlaying { player.play() }
        player.scheduleBuffer(buffer, at: nil, options: [], completionHandler: nil)
    }

    private static func tone(frequency: Double, seconds: Double, gain: Float, format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let frames = AVAudioFrameCount(format.sampleRate * seconds)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames), let data = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = frames
        let n = Int(frames)
        for i in 0..<n {
            let t = Double(i) / format.sampleRate
            let attack = min(1, t / 0.005)
            let decay = exp(-t * (6 / seconds))
            data[i] = Float(sin(2 * .pi * frequency * t)) * gain * Float(attack * decay)
        }
        return buffer
    }
}
