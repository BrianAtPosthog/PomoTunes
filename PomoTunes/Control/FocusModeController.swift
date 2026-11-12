import AppKit
import Foundation
import Observation

/// Turns Do Not Disturb on for focus phases and off otherwise. macOS has no public API for Focus,
/// so this runs two user-installed Shortcuts ("PomoTunes Focus On" / "PomoTunes Focus Off") via
/// the `shortcuts` command-line tool. The app ships both as signed .shortcut files; "Install"
/// opens them so the Shortcuts app can add them. With Focus sharing across devices (the default),
/// the same DND reaches the iPhone and Watch.
@MainActor @Observable
final class FocusModeController {
    static let onName = "PomoTunes Focus On"
    static let offName = "PomoTunes Focus Off"

    private(set) var installed = false
    private(set) var lastError: String?
    private(set) var active = false
    @ObservationIgnored private let queue = DispatchQueue(label: "PomoTunes.FocusMode", qos: .userInitiated)

    init() { refresh() }

    /// Re-checks whether both shortcuts exist.
    func refresh() {
        queue.async { [weak self] in
            let names = Self.run(["list"]).output.split(separator: "\n").map(String.init)
            let ok = names.contains(Self.onName) && names.contains(Self.offName)
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.installed = ok } }
        }
    }

    /// Opens the bundled .shortcut files; Shortcuts asks the user to add each one.
    func install() {
        for name in [Self.onName, Self.offName] {
            if let url = Bundle.main.url(forResource: name, withExtension: "shortcut") {
                NSWorkspace.shared.open(url)
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak self] in self?.refresh() }
    }

    func set(_ on: Bool) {
        guard installed, on != active else { return }
        active = on
        let name = on ? Self.onName : Self.offName
        queue.async { [weak self] in
            let result = Self.run(["run", name])
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self?.lastError = result.status == 0 ? nil : "Shortcut '\(name)' failed: \(result.output.trimmingCharacters(in: .whitespacesAndNewlines))"
                }
            }
        }
    }

    nonisolated private static func run(_ args: [String]) -> (status: Int32, output: String) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
        p.arguments = args
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = pipe
        do {
            try p.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            p.waitUntilExit()
            return (p.terminationStatus, String(decoding: data, as: UTF8.self))
        } catch {
            return (-1, error.localizedDescription)
        }
    }
}
