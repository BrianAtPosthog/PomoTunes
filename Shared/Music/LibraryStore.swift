import Foundation
import Observation
import PomoCore

/// Where the built-in library's files live: bundled tracks inside the app, the rest downloaded
/// on demand into Application Support. Also runs the downloads.
@MainActor @Observable
final class LibraryStore {
    static let shared = LibraryStore()

    enum State: Equatable {
        case idle
        case downloading(done: Int, total: Int)
        case failed(String)
    }

    private(set) var state: [LibraryGenre: State] = [:]
    /// Which downloadable files are present. Refreshed on demand.
    private(set) var downloaded: Set<String> = []
    @ObservationIgnored private var tasks: [LibraryGenre: Task<Void, Never>] = [:]

    /// Where the full library is hosted. Override with POMOTUNES_LIBRARY_URL for local testing.
    static var baseURL: URL {
        if let s = ProcessInfo.processInfo.environment["POMOTUNES_LIBRARY_URL"], let u = URL(string: s) { return u }
        return URL(string: "https://github.com/BrianAtPosthog/PomoTunes/releases/download/library-v1")!
    }

    init() { refresh() }

    private var downloadsDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = base.appendingPathComponent("PomoTunes/Library", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    func refresh() {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: downloadsDirectory.path)) ?? []
        downloaded = Set(names.filter { $0.hasSuffix(".m4a") })
    }

    /// Local file for a track, or nil if it isn't bundled or downloaded.
    func localURL(for track: LibraryTrack) -> URL? {
        if track.bundled {
            let name = (track.file as NSString).deletingPathExtension
            return Bundle.main.url(forResource: name, withExtension: "m4a")
        }
        let url = downloadsDirectory.appendingPathComponent(track.file)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    func availableTracks(_ genre: LibraryGenre) -> [LibraryTrack] {
        genre.tracks.filter { localURL(for: $0) != nil }
    }

    func isFullyDownloaded(_ genre: LibraryGenre) -> Bool {
        genre.downloadableTracks.allSatisfy { downloaded.contains($0.file) }
    }

    func download(_ genre: LibraryGenre) {
        guard tasks[genre] == nil else { return }
        let missing = genre.downloadableTracks.filter { !downloaded.contains($0.file) }
        guard !missing.isEmpty else { return }
        state[genre] = .downloading(done: 0, total: missing.count)
        tasks[genre] = Task { [weak self] in
            var done = 0
            for track in missing {
                if Task.isCancelled { break }
                do {
                    let remote = Self.baseURL.appendingPathComponent(track.file)
                    let (tmp, response) = try await URLSession.shared.download(from: remote)
                    guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                        throw URLError(.badServerResponse)
                    }
                    guard let self else { return }
                    let dest = self.downloadsDirectory.appendingPathComponent(track.file)
                    try? FileManager.default.removeItem(at: dest)
                    try FileManager.default.moveItem(at: tmp, to: dest)
                    done += 1
                    self.downloaded.insert(track.file)
                    self.state[genre] = .downloading(done: done, total: missing.count)
                } catch {
                    guard let self else { return }
                    self.state[genre] = Task.isCancelled ? .idle : .failed("Download failed: \(error.localizedDescription)")
                    self.tasks[genre] = nil
                    return
                }
            }
            guard let self else { return }
            self.state[genre] = .idle
            self.tasks[genre] = nil
        }
    }

    func cancelDownload(_ genre: LibraryGenre) {
        tasks[genre]?.cancel()
        tasks[genre] = nil
        state[genre] = .idle
    }

    func removeDownloads(_ genre: LibraryGenre) {
        cancelDownload(genre)
        for track in genre.downloadableTracks {
            try? FileManager.default.removeItem(at: downloadsDirectory.appendingPathComponent(track.file))
        }
        refresh()
    }
}
