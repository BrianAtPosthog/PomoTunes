import AVFoundation
import Foundation
import PomoCore

/// Generates brown/pink/white noise and rain on the fly with AVAudioEngine. No files, no network.
@MainActor
final class AmbientPlayer: MusicPlayer {
    private let audio = AVAudioEngine()
    private let generator = NoiseGenerator()
    private var sourceNode: AVAudioSourceNode?
    private(set) var pick: MusicPick?
    var desiredPlaying = false
    var loopSingleTrack = true
    private(set) var nowPlaying = ""
    private(set) var lastStatus = "idle"

    func load(_ newPick: MusicPick?) {
        guard let newPick, let sound = AmbientSound(url: newPick.url) else { return }
        if pick?.url == newPick.url { return }   // keep whatever the user skipped to
        pick = newPick
        generator.kind = sound
        nowPlaying = sound.title
        setUpGraphIfNeeded()
    }

    func reconcile() {
        guard pick != nil else { return }
        if desiredPlaying, !audio.isRunning {
            #if os(iOS)
            try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
            try? AVAudioSession.sharedInstance().setActive(true)
            #endif
            do { try audio.start(); lastStatus = "playing" } catch { lastStatus = "audio-error" }
        } else if !desiredPlaying, audio.isRunning {
            audio.pause()
            lastStatus = "paused"
        } else {
            lastStatus = desiredPlaying ? "playing" : "paused"
        }
    }

    func skipTrack() {
        let all = AmbientSound.allCases
        guard let i = all.firstIndex(of: generator.kind) else { return }
        let next = all[(i + 1) % all.count]
        generator.kind = next
        nowPlaying = next.title
    }

    func show() {}

    func setVolumeScale(_ scale: Float) {
        audio.mainMixerNode.outputVolume = 0.35 * max(0, min(1, scale))
    }

    private func setUpGraphIfNeeded() {
        guard sourceNode == nil else { return }
        let sampleRate = audio.outputNode.outputFormat(forBus: 0).sampleRate
        let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)!
        let generator = self.generator
        let node = AVAudioSourceNode(format: format) { _, _, frameCount, audioBufferList -> OSStatus in
            let buffers = UnsafeMutableAudioBufferListPointer(audioBufferList)
            guard let out = buffers.first?.mData?.assumingMemoryBound(to: Float.self) else { return noErr }
            generator.render(into: out, count: Int(frameCount), sampleRate: Float(sampleRate))
            return noErr
        }
        audio.attach(node)
        audio.connect(node, to: audio.mainMixerNode, format: format)
        audio.mainMixerNode.outputVolume = 0.35
        audio.prepare()
        sourceNode = node
    }
}

/// Runs on the audio render thread. `kind` is a plain var written from the main thread; a torn
/// read just means one buffer of the old sound, which is fine.
final class NoiseGenerator: @unchecked Sendable {
    var kind: AmbientSound = .brown
    private var brown: Float = 0
    private var pink: [Float] = Array(repeating: 0, count: 7)
    private var rainEnvelope: Float = 0.5
    private var rainTarget: Float = 0.5
    private var dropLeft = 0
    private var dropGain: Float = 0
    private var rng = SystemRandomNumberGenerator()

    private func white() -> Float { Float.random(in: -1...1, using: &rng) }

    private func pinkSample(_ w: Float) -> Float {
        pink[0] = 0.99886 * pink[0] + w * 0.0555179
        pink[1] = 0.99332 * pink[1] + w * 0.0750759
        pink[2] = 0.96900 * pink[2] + w * 0.1538520
        pink[3] = 0.86650 * pink[3] + w * 0.3104856
        pink[4] = 0.55000 * pink[4] + w * 0.5329522
        pink[5] = -0.7616 * pink[5] - w * 0.0168980
        let out = pink[0] + pink[1] + pink[2] + pink[3] + pink[4] + pink[5] + pink[6] + w * 0.5362
        pink[6] = w * 0.115926
        return out * 0.11
    }

    private func brownSample(_ w: Float) -> Float {
        brown = (brown + 0.02 * w) / 1.02
        return brown * 3.5
    }

    func render(into out: UnsafeMutablePointer<Float>, count: Int, sampleRate: Float) {
        let kind = self.kind
        for i in 0..<count {
            let w = white()
            switch kind {
            case .white:
                out[i] = w * 0.25
            case .pink:
                out[i] = pinkSample(w)
            case .brown:
                out[i] = brownSample(w)
            case .rain:
                // Steady hiss (pink) with a slowly wandering level, plus occasional heavier drops.
                if i % 2048 == 0 { rainTarget = Float.random(in: 0.35...0.8, using: &rng) }
                rainEnvelope += (rainTarget - rainEnvelope) * 0.0005
                if dropLeft == 0, Float.random(in: 0...1, using: &rng) < 0.00008 {
                    dropLeft = Int(sampleRate * Float.random(in: 0.01...0.04, using: &rng))
                    dropGain = Float.random(in: 0.2...0.5, using: &rng)
                }
                var s = pinkSample(w) * rainEnvelope
                if dropLeft > 0 { s += w * dropGain * (Float(dropLeft) / sampleRate * 25); dropLeft -= 1 }
                out[i] = s
            }
        }
    }
}
