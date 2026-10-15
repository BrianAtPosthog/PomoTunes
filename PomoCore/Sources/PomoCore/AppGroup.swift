import Foundation
import Security

/// Shared storage between the menu bar app and the widget extension.
public enum AppGroup {
    /// The App Group identifier, read from this process's own code-signing entitlements.
    /// The entitlements file uses `$(TeamIdentifierPrefix)com.brianyoung.pomotunes`, so the
    /// final value depends on which team signed the build. Reading it back here means the
    /// app and the widget always agree, whatever Apple ID / Personal Team you sign with.
    public static let identifier: String? = {
        guard let task = SecTaskCreateFromSelf(nil),
              let value = SecTaskCopyValueForEntitlement(task, "com.apple.security.application-groups" as CFString, nil),
              let groups = value as? [String],
              let first = groups.first, !first.isEmpty else { return nil }
        return first
    }()

    /// UserDefaults shared by the app and the widget. Falls back to the standard defaults when
    /// no App Group is available (the app still works; the widget just won't see updates).
    public static let defaults: UserDefaults = {
        if let id = identifier, let shared = UserDefaults(suiteName: id) { return shared }
        return .standard
    }()
}
