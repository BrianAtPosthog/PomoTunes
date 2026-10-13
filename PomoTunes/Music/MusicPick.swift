import Foundation

enum MusicProvider: String, Codable {
    case youtubeMusic
    case spotify

    var displayName: String {
        switch self {
        case .youtubeMusic: return "YouTube Music"
        case .spotify: return "Spotify"
        }
    }

    var homeURL: URL {
        switch self {
        case .youtubeMusic: return URL(string: "https://music.youtube.com/")!
        case .spotify: return URL(string: "https://open.spotify.com/")!
        }
    }
}

/// A saved link the user can play during focus or break time.
struct MusicPick: Codable, Identifiable, Hashable {
    var id = UUID()
    var title: String
    var url: URL
    var provider: MusicProvider
    /// True for a single song/track (as opposed to a playlist or album).
    var isSingleTrack: Bool

    /// Parses what the user pasted. Accepts YouTube Music, plain YouTube (youtube.com / youtu.be),
    /// and Spotify links. Plain YouTube links are rewritten to music.youtube.com, which plays any
    /// YouTube video or playlist ID inside the YouTube Music player.
    static func parse(_ raw: String) -> MusicPick? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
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
    func fetchTitle() async -> String {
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
        case .spotify:
            return URL(string: "https://open.spotify.com/oembed?url=" + (url.absoluteString.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? url.absoluteString))
        }
    }
}
