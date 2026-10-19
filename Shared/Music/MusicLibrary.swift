import Foundation
import Observation
import PomoCore

/// The user's saved links, persisted in the app's own UserDefaults, plus the built-in sounds.
@MainActor @Observable
final class MusicLibrary {
    private(set) var picks: [MusicPick] = []
    private static let key = "musicLibrary"

    /// Built-in ambient sounds first, then the user's links.
    var allPicks: [MusicPick] { LibraryGenre.allCases.map(\.pick) + AmbientSound.allCases.map(\.pick) + picks }

    init() {
        if let data = UserDefaults.standard.data(forKey: Self.key),
           let saved = try? JSONDecoder().decode([MusicPick].self, from: data) {
            picks = saved
        }
    }

    func pick(id: UUID?) -> MusicPick? {
        guard let id else { return nil }
        return allPicks.first { $0.id == id }
    }

    /// Adds a pasted link. Returns the new pick, or nil if the link isn't supported.
    /// The title is upgraded in the background once oEmbed answers.
    @discardableResult
    func add(_ raw: String) -> MusicPick? {
        guard let pick = MusicPick.parse(raw) else { return nil }
        if let existing = allPicks.first(where: { $0.url == pick.url }) { return existing }
        picks.append(pick)
        save()
        Task { [weak self] in
            let title = await pick.fetchTitle()
            self?.rename(id: pick.id, to: title)
        }
        return pick
    }

    func rename(id: UUID, to title: String) {
        guard let i = picks.firstIndex(where: { $0.id == id }), !title.isEmpty else { return }
        picks[i].title = title
        save()
    }

    func remove(id: UUID) {
        picks.removeAll { $0.id == id }
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(picks) {
            UserDefaults.standard.set(data, forKey: Self.key)
        }
    }
}
