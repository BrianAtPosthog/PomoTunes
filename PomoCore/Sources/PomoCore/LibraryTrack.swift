import Foundation

/// The two built-in music collections.
public enum LibraryGenre: String, Codable, CaseIterable, Sendable {
    case lofi, piano

    public var title: String {
        switch self {
        case .lofi: return "Lo-fi beats"
        case .piano: return "Classical piano"
        }
    }

    public var url: URL { URL(string: "pomotunes://library/\(rawValue)")! }

    /// Fixed IDs so saved configs keep pointing at the same collection.
    public var pick: MusicPick {
        let id = UUID(uuidString: "00000000-0000-0000-0000-0000000000\(self == .lofi ? "11" : "12")")!
        return MusicPick(id: id, title: title, url: url, provider: .library, isSingleTrack: false)
    }

    public init?(url: URL) {
        guard url.scheme == "pomotunes", url.host == "library" else { return nil }
        self.init(rawValue: url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/")))
    }

    public var tracks: [LibraryTrack] { LibraryCatalog.tracks.filter { $0.genre == self } }
    public var bundledTracks: [LibraryTrack] { tracks.filter(\.bundled) }
    public var downloadableTracks: [LibraryTrack] { tracks.filter { !$0.bundled } }
    public var downloadableBytes: Int { downloadableTracks.reduce(0) { $0 + $1.bytes } }
    public var totalMinutes: Int { tracks.reduce(0) { $0 + $1.durationSeconds } / 60 }
}

/// One track in the built-in library. `bundled` tracks ship inside the app; the rest can be
/// downloaded on demand.
public struct LibraryTrack: Codable, Identifiable, Hashable, Sendable {
    public var id: String { file }
    public var file: String
    public var genre: LibraryGenre
    public var title: String
    public var artist: String
    public var license: String
    public var licenseURL: String
    public var source: String
    public var durationSeconds: Int
    public var bytes: Int
    public var bundled: Bool

    public init(file: String, genre: LibraryGenre, title: String, artist: String, license: String, licenseURL: String,
                source: String, durationSeconds: Int, bytes: Int, bundled: Bool) {
        self.file = file; self.genre = genre; self.title = title; self.artist = artist; self.license = license
        self.licenseURL = licenseURL; self.source = source; self.durationSeconds = durationSeconds; self.bytes = bytes; self.bundled = bundled
    }
}
