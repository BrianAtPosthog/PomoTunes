# PomoTunes: running context log

Where the project is, what has been decided, what broke and how it was fixed. Updated at the
end of each working session. Newest entries at the bottom of each section. See also
`docs/ROADMAP.md` (the plan), `README.md` (setup for users), `CREDITS.md` (music provenance).

## Status as of 2026-10-20

| Target | State |
|---|---|
| macOS menu bar app + widget | Working, used daily by Brian. Built from the command line and run as an ad-hoc signed copy (`dist/PomoTunes.app`); not yet run from Xcode with his Personal Team. |
| iPhone app + home/lock-screen widgets + Live Activity | Working in the iOS 27 simulator. Not yet on a real phone. |
| Apple Watch app | Working in the watchOS 27 simulator (mirrors the phone, sends commands back). Buttons and haptics not yet exercised. |
| Android + Wear OS | Not started. JDK 21 and Android SDK (API 35) are installed on Brian's Mac; no Android Studio. |
| Web app | Not started. |
| Cross-device sync | Not started. Design chosen (below); waiting on a Firebase project from Brian. |
| Tasks + MCP + DND (Mac) | Built 2026-11-12: tasks window, MCP server verified end to end, DND via Shortcuts (install pending Brian's click). |
| Analytics (PostHog) | Proposed, not decided. |

Repo: `/Users/brianyoung/Claudecode/PomoTunes`, `main`, ~30 commits, pushed to the private repo `BrianAtPosthog/PomoTunes`.

## Scope

A Pomodoro timer whose music follows the phases, on every device Brian uses, synced.

In scope now: Mac, iPhone, Apple Watch (Swift/SwiftUI, shared `PomoCore` package); Android and
Wear OS (Kotlin) next; a web app after that as both a client and the marketing/download page.
Music sources: YouTube Music, Spotify, a built-in library (lo-fi + solo piano), and generated
ambient sound. Breaks with optional long breaks and guided breathing. Countdown dings. Widgets,
lock screen, Dynamic Island. First-launch intro with a demo session.

Out of scope / parked: Apple Music (Brian doesn't subscribe; also needs the paid program on
phones), Tidal/Amazon/Deezer (no control APIs), podcasts, global keyboard shortcuts (needs
Accessibility permission), Do Not Disturb automation.

## Decisions

- **Native Swift + Kotlin, not React Native.** RN would only cover the phone screens; the menu
  bar app, widgets, and watch apps must be Swift anyway. SwiftUI shares Mac/iPhone/Watch code.
- **Free Apple ID for now; pay for the Developer Program later.** Everything is built so paying
  changes nothing: App Group IDs come from `$(TeamIdentifierPrefix)`, no iCloud, no push.
  Consequences: iPhone/Watch installs expire after 7 days, no TestFlight, no App Store yet.
- **YouTube Music on the Mac is an embedded web view** (WKWebView with Safari's user agent;
  YouTube Music refuses WebKit's default UA). Google sign-in works in it (tested). JavaScript
  presses play/pause/next/repeat and is re-asserted every 2 s. On phones there is no YouTube
  Music API; the app just opens the YouTube Music app.
- **Spotify on the Mac drives the Spotify desktop app with Apple Events**, not the web player.
  Needs the automation entitlement + sandbox exception and a one-time macOS permission dialog.
  On phones: Spotify's SDK, pending a Client ID from Brian.
- **Built-in music is human-made and license-checked**: HoliznaCC0 and Lee Rosevere (lo-fi),
  Kimiko Ishizaka's Open Goldberg Variations (CC0), Musopen Satie/Chopin, two Mozart K. 330
  movements (share-alike licenses, credited). 16 tracks (60 min, 43 MB) are bundled; 56 more
  (113 MB) download on demand from a GitHub release. Full provenance in `CREDITS.md`. Brian
  may still buy the itch.io "Lo-Fi Music Pack PRO" and commission a pianist on Fiverr for
  fully-owned recordings; not done.
- **Sync design (not built yet):** one Firestore document per "session group"; the device that
  started the session is the host and drives music; other devices display and send commands.
  Devices get anonymous Firebase identities and pair with a 6-digit code: no login. Watches
  sync through their phones (WatchConnectivity / Data Layer). Google sign-in optional later.
- **Long breaks** are a setting ("every N pomodoros", off by default), added after Brian asked.
- **Breathing** at the start of breaks: box (4-4-4-4) or star (five in/out pairs); duration
  30 to 120 s; shown in the Mac popover and a floating panel, the iPhone session screen, and
  the Watch. Derived purely from timer state so every screen agrees.
- **Countdown dings** in the last 10 s of every phase: generated tones on Mac/iPhone, haptics
  on iPhone and Watch, a "10 seconds left" notification when the phone app is backgrounded.
  Ticks were made louder (gain 0.7 / final 0.9) on 2026-10-20 after Brian found them quiet.
- **Music fades out** over the same last 10 s (ease-out curve, 1.0 → 0.05) on every player:
  YouTube Music scales the page's video volume, Spotify scales its own volume via Apple Events,
  ambient and the built-in library scale their mixers. The user's own level is remembered and
  restored when the next phase starts. Toggle "Fade the music out at the end", on by default.
- **The Xcode project is generated with XcodeGen** from `project.yml` and committed. After
  adding files, run `xcodegen generate` (forgetting this is the #1 cause of "cannot find X in
  scope" build failures).
- **Design language:** countdown inside a ring, orange focus / teal break / green done, rounded
  numerals, same layout on every screen. Generated app icon in `PomoTunes/Assets.xcassets`.

- **Tasks live in PomoTunes** (2026-11-12), not in Brian's separate task-tracker: a SQLite
  database in the App Group container (`PomoCore/TaskStore`), schema a subset of the tracker's
  plus pomodoro counts. A full Mac window (Today / Up next / Done / Stats) with quick-add, task
  editor, notes, and a session strip. Tasks will sync across devices with the session sync.
- **MCP server** `pomotunes-mcp` ships inside the app bundle (Swift, stdio JSON-RPC) and talks to
  the app's localhost control API (port 3790, bearer token in Application Support/control.json).
  It reads and writes tasks and drives the timer: 15 tools. Register with
  `claude mcp add --scope user pomotunes -- <app>/Contents/MacOS/pomotunes-mcp`.
- **The window is the app** (2026-11-12, Brian's call): opens at launch, Dock icon on by default,
  pages Focus (setup + "start on a task", or the big ring while running), Tasks, Stats, Music,
  Settings. The menu bar popover is a glance only: countdown, phase, task, now playing, and
  pause/skip phase/next track/stop plus "Open PomoTunes".
- **Do Not Disturb during focus**, on by default, via two bundled signed Shortcuts run with the
  `shortcuts` CLI (confirmed to work from the sandbox). Off on breaks, pause, stop, finish.

## Issues and fixes (chronological)

1. **Xcode wasn't installed.** `mas install` needs sudo; opened the App Store page instead and
   Brian installed Xcode 27. `xcode-select` still points at the Command Line Tools (switching
   needs sudo), so `scripts/build.sh` sets `DEVELOPER_DIR` to Xcode.app itself.
2. **macOS 27 SDK breaks `swiftc`-only builds** (`@State` became a macro whose plugin only ships
   in Xcode). `scripts/build-without-xcode.sh` targets the macOS 26 SDK instead.
3. **YouTube Music said "not optimized for your browser"** in the web view. Fixed with Safari's
   user-agent string.
4. **The menu bar item seemed missing.** It was there; macOS 26 attributes status items to
   Control Center in the window list, and Brian hadn't found the icon yet.
5. **Spotify paused/resumed in a loop.** Two Spotify controllers (focus and break) fought over
   one app. Fixed with a single shared controller that only lets the active phase's player play.
6. **Spotify single tracks restarted every 2 s.** Spotify plays regional variants with different
   IDs. Now loops by the track ID Spotify actually reports after our play command.
7. **Break music didn't start with Spotify on both sides** (twice). (a) A pick that changed
   while Spotify was already playing never got a play command. (b) A status check for the old
   playlist finishing after the switch marked the new one as started. Fixed with "always start
   a newly loaded pick" and a generation counter that drops stale results. Verified live.
8. **Spotify permission re-asked after every rebuild** of the ad-hoc copy; a missed dialog
   looks like "music never starts". The session view now shows a yellow notice with a link to
   System Settings. Real fix: run from Xcode with the Personal Team so the signature is stable.
9. **Phones suspend the app mid-session.** Engine gained `catchUp()` (walks through missed phases
   from the wall clock) and `upcomingPhaseEnds()` for pre-scheduled local notifications. A bug
   where `advance()` reset the clock made catch-up only move one phase; caught by a unit test.
10. **Watch showed "No session"** because the phone sent its first snapshot before the link had
    activated. The bridge now keeps the latest snapshot and re-sends on activation/reachability.
11. **Passing `-sdk iphonesimulator` to xcodebuild** forced the embedded Watch app onto the
    iPhone SDK and collided with the app's product name. Use only `-destination`; the watch
    product is now `PomoTunesWatch`.
12. **Widget targets compile `Shared/UI`**, so anything there must not reference app-only types
    (LibraryStore, ActivityKit on macOS). `Shared/Music` is app-only; Live Activity files are
    `#if os(iOS)`; CreditsView moved to `Shared/Music`.
13. **Snapshotting the Mac popover offscreen** doesn't work (ImageRenderer skips AppKit
    controls; window capture needs Screen Recording permission). Verified Mac UI via the
    SwiftUI-only parts and the running app; iPhone UI via simulator screenshots.
14. **Live Activity pause button appeared to end the activity** once; logging showed the intent
    path is fine and a later tap worked. Likely the first tap landed after the island collapsed.
15. **PomoTunes kept pausing Spotify on Brian's phone** after he walked away from the Mac.
    Spotify's desktop app is a Spotify Connect remote, so every "make sure it's paused" command
    hit the phone. New rule (2026-10-30): the app only enforces *playing*; when a session is
    paused/stopped/finished or a break says "pause the music", it sends one pause and then lets
    go until the next phase that wants music. A first version dropped that single pause when a
    status check was in flight; it's now held and delivered when the step completes.
    Known limit: when a focus phase starts while Spotify is playing on the phone, the Mac's
    play command goes to the active Connect device (the phone). Not fixable via Apple Events.
16. **Music licensing.** FMA downloads need a login and Bandcamp needs an email, so those
    sources (Broke For Free, Loyalty Freak Music) were left for Brian; everything bundled came
    from direct-download sources with licenses verified on the page.

## How we work

- Build after every step: `scripts/build.sh --no-sign` (Mac, Xcode), the iOS command in
  `docs/ROADMAP.md`, `cd PomoCore && swift test` (12 unit tests).
- Smoke-test headlessly with env vars (`POMOTUNES_AUTOSTART`, `POMOTUNES_LOG`,
  `POMOTUNES_BREATHING`, `POMOTUNES_SKIP_TRACK_AT`, `POMOTUNES_DOWNLOAD_LIBRARY`,
  `POMOTUNES_LIBRARY_URL`, `POMOTUNES_RESET_ONBOARDING`; on the simulator prefix with
  `SIMCTL_CHILD_`). See `PomoTunes/DebugHooks.swift` and `PhoneModel.debugAutostartIfRequested`.
- Small commits with clear messages. Things Claude can't verify (audio audibility, real
  devices, permission dialogs) are called out for Brian to test by hand.

## Open items (waiting on Brian)

0. Create the public repo `BrianAtPosthog/pomotunes-library` on github.com/new (the fine-grained
   token Brian signed in with can't create repos), then run `scripts/make-library-release.sh`
   to publish release v1 with the 56 downloadable tracks. The code repo is pushed and private.
2. Create the Firebase project (Firestore, test mode) and drop `GoogleService-Info.plist`
   into `PomoTunes/`; then sync gets built.
3. Spotify developer app Client ID (redirect `pomotunes://spotify-callback`) for phone control.
4. Decide on PostHog analytics (proposed: anonymous events, in-app switch, opt-in when public).
5. Run the Mac app from Xcode once with the Personal Team (stable Spotify permission, widget
   in the gallery); run the iPhone app on the real phone.
6. Optional purchases: itch.io lo-fi pack, Fiverr pianist commission; drop files in
   `music-sources/`.

## Next up (Claude)

Sync (once Firebase exists) → Android app + widget → Wear OS → web app and download page.
Smaller: task label + session history, launch at login, ambient volume/fades, Siri intents,
Watch complications and "start from the wrist", PostHog if approved.
