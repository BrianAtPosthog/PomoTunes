# PomoTunes roadmap

One Pomodoro session, visible and controllable from every device, with music that follows the
phases. Decided 2026-10-15.

## Platforms and languages

| Target | Language | Music control | Notes |
|---|---|---|---|
| macOS menu bar app + widget | Swift / SwiftUI | YouTube Music (web view), Spotify (Apple Events), ambient | Done except ambient |
| iPhone + widget | Swift / SwiftUI | Spotify (iOS SDK), ambient, YouTube Music = open the app | Shares `PomoCore` |
| Apple Watch | Swift / SwiftUI | Display + controls, ambient | Syncs via the iPhone (WatchConnectivity) |
| Android + widget | Kotlin / Compose | Spotify (Android SDK), ambient, YouTube Music = open the app | Also runs on Chromebooks |
| Wear OS | Kotlin / Compose | Display + controls, ambient | Syncs via the phone (Data Layer) |
| Web | TypeScript | Spotify (Web API, Premium), ambient | Full client + marketing/download page |

## Sync

One session document per user in Firebase Firestore (free tier; Swift, Kotlin, and web SDKs).
Fields: phase, phaseEnd, remaining (when paused), current/total pomodoros, config, music picks,
`hostDeviceID`, `updatedAt`, and a small `command` field (pause/resume/skip/skipTrack) that any
device can write and the host device applies. The host is whichever device started the session
and is the only one that drives music. Watches relay through their phones.

## Phases

1. **Mac** — done 2026-10-15: `PomoCore` package with tests, skip track, ambient sounds,
   design pass + app icon.
2. **Sync**: Firestore document + anonymous/Google sign-in, Mac as first host. Waiting on
   Brian's Firebase project (`GoogleService-Info.plist`).
3. **iPhone + widget** — built 2026-10-15, runs in the iOS Simulator (ambient audio, local
   notifications, catch-up after suspension). **Apple Watch** — built, embedded in the iPhone
   app, syncs over WatchConnectivity; not yet run in a simulator. Spotify on the phone needs
   a Spotify developer app (client ID) — Brian to register at developer.spotify.com.
4. **Android + widget**, then **Wear OS**.
5. **Web app** + download page.

## Build targets and schemes

| Scheme | Destination | Notes |
|---|---|---|
| PomoTunes | My Mac | menu bar app + Mac widget |
| PomoTunesiOS | iPhone simulator or device | embeds the iOS widget and the Watch app |
| PomoTunesWatch | Watch simulator (paired) | normally run via the iPhone scheme |

Regenerate the project with `xcodegen generate` after adding files.

## Known constraints

- Free Apple ID: iPhone/Watch builds expire after 7 days, no iCloud, no TestFlight, no push.
  Everything here works on the free path; paying later changes nothing in the design.
- YouTube Music has no API outside the Mac web view trick; phones and web can only open it.
- Brian has Spotify Premium and YouTube Music Premium, not Apple Music (2026-10-15). Apple
  Music is deferred: on the Mac it would be Music.app scripting (catalog playback could not be
  started that way in testing), on phones/web it needs the paid program's MusicKit token.
- Spotify playback control through the Web API needs Premium (Brian has it).

## Design direction

Quiet and warm. The countdown is the hero: large rounded numerals inside a progress ring.
Orange = focus, teal = break, green = done. Light and dark. The same layout language on every
screen size so the apps feel like one product.

## Built-in music

`music-sources/` (git-ignored) holds the re-encoded library (96k AAC) and `library.json`, the
catalog. `scripts/generate-library.py` turns the catalog into `PomoCore/.../LibraryCatalog.swift`,
copies the starter tracks into `Shared/Resources/Library` (bundled in the Mac and iPhone apps),
and writes `CREDITS.md`. `scripts/make-library-release.sh` assembles the downloadable tracks and
publishes them as release `v1` of the public repo `BrianAtPosthog/pomotunes-library`; `LibraryStore.baseURL` must point at that release.
Sources, licenses, and provenance: see CREDITS.md. Lo-fi: 35 tracks / 104 min; piano: 37 / 108 min;
16 tracks (60 min, 43 MB) are bundled, the rest download on demand.
