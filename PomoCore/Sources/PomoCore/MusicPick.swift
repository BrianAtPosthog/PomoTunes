import Foundation

public enum MusicProvider: String, Codable, Sendable {
    case youtubeMusic
    case spotify
    /// Built-in generated sound (noise, rain). Works everywhere, offline, no account.
    case ambient
    /// The built-in music library (bundled + downloadable tracks).
    case library

    public var displayName: String {
        switch self {
        case .youtubeMusic: return "YouTube Music"
        case .spotify: return "Spotify"
        case .ambient: return "Ambient"
        case .library: return "Built-in music"
        }
    }

    public var homeURL: URL {
        switch self {
        case .youtubeMusic: return URL(string: "https://music.youtube.com/")!
        case .spotify: return URL(string: "https://open.spotify.com/")!
        case .ambient: return URL(string: "pomotunes://ambient")!
        case .library: return URL(string: "pomotunes://library")!
        }
    }
}

/// The built-in sounds. Their "links" are `pomotunes://ambient/<kind>` so they fit the same
/// MusicPick model as streaming links.
public enum AmbientSound: String, CaseIterable, Codable, Sendable {
    case brown, pink, white, rain

    public var title: String {
        switch self {
        case .brown: return "Brown noise"
        case .pink: return "Pink noise"
        case .white: return "White noise"
        case .rain: return "Rain"
        }
    }

    public var url: URL { URL(string: "pomotunes://ambient/\(rawValue)")! }

    public var pick: MusicPick {
        MusicPick(id: UUID(uuidString: "00000000-0000-0000-0000-00000000000\(AmbientSound.allCases.firstIndex(of: self)! + 1)")!,
                  title: title, url: url, provider: .ambient, isSingleTrack: true)
    }

    public init?(url: URL) {
        guard url.scheme == "pomotunes", url.host == "ambient" else { return nil }
        self.init(rawValue: url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/")))
    }
}

/// A saved link the user can play during focus or break time.
public struct MusicPick: Codable, Identifiable, Hashable, Sendable {
    public var id = UUID()
    public var title: String
    public var url: URL
    public var provider: MusicProvider
    /// True for a single song/track (as opposed to a playlist or album).
    public var isSingleTrack: Bool

    public init(id: UUID = UUID(), title: String, url: URL, provider: MusicProvider, isSingleTrack: Bool) {
        self.id = id
        self.title = title
        self.url = url
        self.provider = provider
        self.isSingleTrack = isSingleTrack
    }

    /// Parses what the user pasted. Accepts YouTube Music, plain YouTube (youtube.com / youtu.be),
    /// and Spotify links. Plain YouTube links are rewritten to music.youtube.com, which plays any
    /// YouTube video or playlist ID inside the YouTube Music player.
    public static func parse(_ raw: String) -> MusicPick? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        if let u = URL(string: text), let sound = AmbientSound(url: u) { return sound.pick }
        if let u = URL(string: text), let genre = LibraryGenre(url: u) { return genre.pick }
        if !text.lowercased().hasPrefix("http") { text = "https://" + text }
        guard let comps = URLComponents(string: text), let host = comps.host?.lowercased() else { return nil }
        let items = comps.queryItems ?? []
        func query(_ name: String) -> String? { items.first { $0.name == name }?.value }

        if host == "youtu.be" {
            let id = comps.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            guard !id.isEmpty, let url = URL(string: "https://music.youtube.com/watch?v=\(id)") else { return nil }
            return MusicPick(title: "YouTube video", url: url, provider: .youtubeMusic, isSingleTrack: true)
        }

        if host.hasSuffix("youtube.com") {
            let path = comps.path
            if path == "/watch", let v = query("v") {
                var urlString = "https://music.youtube.com/watch?v=\(v)"
                let list = query("list")
                if let list { urlString += "&list=\(list)" }
                guard let url = URL(string: urlString) else { return nil }
                return MusicPick(title: list == nil ? "YouTube Music song" : "YouTube Music playlist", url: url, provider: .youtubeMusic, isSingleTrack: list == nil)
            }
            if path == "/playlist", let list = query("list"), let url = URL(string: "https://music.youtube.com/playlist?list=\(list)") {
                return MusicPick(title: "YouTube Music playlist", url: url, provider: .youtubeMusic, isSingleTrack: false)
            }
            if host == "music.youtube.com", path.hasPrefix("/browse/"), let url = URL(string: "https://music.youtube.com\(path)") {
                return MusicPick(title: "YouTube Music album", url: url, provider: .youtubeMusic, isSingleTrack: false)
            }
            return nil
        }

        if host == "open.spotify.com" {
            let parts = comps.path.split(separator: "/").map(String.init)
            // Handles /track/ID and /intl-xx/track/ID
            guard let kindIndex = parts.firstIndex(where: { ["track", "album", "playlist", "artist"].contains($0) }),
                  parts.count > kindIndex + 1 else { return nil }
            let kind = parts[kindIndex], id = parts[kindIndex + 1]
            guard let url = URL(string: "https://open.spotify.com/\(kind)/\(id)") else { return nil }
            return MusicPick(title: "Spotify \(kind)", url: url, provider: .spotify, isSingleTrack: kind == "track")
        }
        return nil
    }

    /// Best-effort human title via the services' oEmbed endpoints. Falls back to the parsed title.
    public func fetchTitle() async -> String {
        guard let endpoint = oEmbedURL else { return title }
        do {
            let (data, _) = try await URLSession.shared.data(from: endpoint)
            if let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any] {
                let t = (obj["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let author = (obj["author_name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                if !t.isEmpty { return author.isEmpty || t.contains(author) ? t : "\(t) · \(author)" }
            }
        } catch { }
        return title
    }

    private var oEmbedURL: URL? {
        switch provider {
        case .youtubeMusic:
            // oEmbed wants a www.youtube.com URL; the IDs are identical.
            let www = url.absoluteString.replacingOccurrences(of: "music.youtube.com", with: "www.youtube.com")
            guard !www.contains("/browse/") else { return nil }
            return URL(string: "https://www.youtube.com/oembed?format=json&url=" + (www.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? www))
        case .ambient, .library:
            return nil
        case .spotify:
            return URL(string: "https://open.spotify.com/oembed?url=" + (url.absoluteString.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? url.absoluteString))
        }
    }
}
