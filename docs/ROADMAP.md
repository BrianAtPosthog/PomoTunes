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

1. **Mac** (now): shared `PomoCore` Swift package (engine, models, sync protocol), skip track,
   built-in ambient sounds, design pass + app icon.
2. **Sync**: Firestore document + anonymous/Google sign-in, Mac as first host.
3. **iPhone + widget**, then **Apple Watch**.
4. **Android + widget**, then **Wear OS**.
5. **Web app** + download page.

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
