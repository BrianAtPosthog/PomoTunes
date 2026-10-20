import AVFoundation
import Foundation
import PomoCore

/// Plays the built-in library: a shuffled, endless queue of whatever tracks of a genre are on
/// this device. Switching genres keeps each genre's place in its queue.
@MainActor
final class LibraryPlayer: NSObject, MusicPlayer, AVAudioPlayerDelegate {
    private let store: LibraryStore
    private var player: AVAudioPlayer?
    private(set) var pick: MusicPick?
    private var genre: LibraryGenre?
    private var queues: [LibraryGenre: [LibraryTrack]] = [:]
    private var positions: [LibraryGenre: Int] = [:]
    private var current: LibraryTrack?

    var desiredPlaying = false
    var loopSingleTrack = true
    private(set) var nowPlaying = ""
    private(set) var lastStatus = "idle"

    override init() {
        self.store = LibraryStore.shared
        super.init()
    }

    func load(_ newPick: MusicPick?) {
        guard let newPick, let g = LibraryGenre(url: newPick.url) else { return }
        guard g != genre else { return }
        player?.stop()
        player = nil
        current = nil
        pick = newPick
        genre = g
        if queues[g] == nil {
            queues[g] = store.availableTracks(g).shuffled()
            positions[g] = 0
        }
    }

    func reconcile() {
        guard let genre else { return }
        if desiredPlaying {
            if let player, player.isPlaying { lastStatus = "playing"; return }
            if let player, current != nil {
                activateSession()
                player.play()
                lastStatus = "playing"
                return
            }
            startCurrentTrack(genre)
        } else {
            if let player, player.isPlaying { player.pause() }
            lastStatus = "paused"
        }
    }

    func skipTrack() {
        guard let genre else { return }
        advance(genre)
        if desiredPlaying { startCurrentTrack(genre) }
    }

    func show() {}

    private var volumeScale: Float = 1

    func setVolumeScale(_ scale: Float) {
        volumeScale = max(0, min(1, scale))
        player?.volume = 0.9 * volumeScale
    }

    // MARK: Private

    private func activateSession() {
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
        try? AVAudioSession.sharedInstance().setActive(true)
        #endif
    }

    private func advance(_ genre: LibraryGenre) {
        var queue = queues[genre] ?? []
        var i = (positions[genre] ?? 0) + 1
        if i >= queue.count {
            // Reshuffle for the next lap, picking up any tracks downloaded meanwhile.
            queue = store.availableTracks(genre).shuffled()
            queues[genre] = queue
            i = 0
        }
        positions[genre] = i
    }

    private func startCurrentTrack(_ genre: LibraryGenre) {
        var queue = queues[genre] ?? []
        if queue.isEmpty {
            queue = store.availableTracks(genre).shuffled()
            queues[genre] = queue
            positions[genre] = 0
        }
        guard !queue.isEmpty else { lastStatus = "no-tracks"; nowPlaying = ""; return }
        let i = min(positions[genre] ?? 0, queue.count - 1)
        let track = queue[i]
        guard let url = store.localURL(for: track) else { advance(genre); lastStatus = "missing-file"; return }
        do {
            let p = try AVAudioPlayer(contentsOf: url)
            p.delegate = self
            p.volume = 0.9 * volumeScale
            activateSession()
            p.play()
            player = p
            current = track
            nowPlaying = "\(track.title) · \(track.artist.components(separatedBy: " (").first ?? track.artist)"
            lastStatus = "playing"
        } catch {
            lastStatus = "audio-error"
        }
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                guard let genre = self.genre else { return }
                self.advance(genre)
                if self.desiredPlaying { self.startCurrentTrack(genre) }
            }
        }
    }
}
