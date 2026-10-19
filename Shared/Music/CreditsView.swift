import PomoCore
import SwiftUI

/// Every built-in track with its performer and license. Required for the attribution licenses,
/// and the decent thing to do for the public-domain ones.
struct CreditsView: View {
    var body: some View {
        List {
            Section {
                Text("PomoTunes ships with, and can download, music by these musicians. Every track was re-encoded from the linked source; nothing else was changed.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            ForEach(LibraryGenre.allCases, id: \.self) { genre in
                Section(genre.title) {
                    ForEach(genre.tracks) { track in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(track.title).font(.callout)
                            HStack(spacing: 6) {
                                Text(track.artist)
                                Text("·")
                                if let url = URL(string: track.licenseURL) {
                                    Link(track.license, destination: url)
                                } else {
                                    Text(track.license)
                                }
                                Text("·")
                                if let url = URL(string: track.source) { Link("source", destination: url) }
                            }
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
            Section("Ambient sounds") {
                Text("Brown, pink, and white noise and rain are generated inside the app.")
                    .font(.callout).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Credits")
    }
}

/// Download / remove controls for one genre of the built-in library.
struct LibraryGenreRow: View {
    var genre: LibraryGenre
    @Bindable var store: LibraryStore

    var body: some View {
        let available = store.availableTracks(genre).count
        let total = genre.tracks.count
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(genre.title).font(.callout)
                Text(subtitle(available: available, total: total))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            switch store.state[genre] ?? .idle {
            case .downloading(let done, let count):
                ProgressView(value: Double(done), total: Double(count)).frame(width: 70)
                Button("Cancel") { store.cancelDownload(genre) }.font(.caption)
            case .failed:
                Button("Retry") { store.download(genre) }.font(.caption)
            case .idle:
                if store.isFullyDownloaded(genre) {
                    Button("Remove") { store.removeDownloads(genre) }.font(.caption)
                } else {
                    Button("Download \(mb(genre.downloadableBytes))") { store.download(genre) }.font(.caption)
                }
            }
        }
    }

    private func subtitle(available: Int, total: Int) -> String {
        if case .failed(let message) = store.state[genre] ?? .idle { return message }
        return "\(available) of \(total) tracks on this device · \(genre.totalMinutes) min total"
    }

    private func mb(_ bytes: Int) -> String { "\(Int((Double(bytes) / 1_000_000).rounded())) MB" }
}
