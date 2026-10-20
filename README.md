# PomoTunes

A small macOS menu bar Pomodoro timer that plays YouTube Music or Spotify while you focus.

- Lives in the menu bar: no Dock icon, the countdown shows right in the bar.
- Before a session you pick the focus length, break length, how many pomodoros, and what to play.
- Music plays during focus. During breaks it either pauses or switches to a different pick.
- Breaks and the next pomodoro start on their own, with a notification and a chime.
- A desktop widget (small and medium) shows time left, the phase, and progress like "2 of 4".
- Single songs loop for the whole pomodoro; playlists and albums play through with repeat on.
- Built-in music: an hour of lo-fi beats and an hour of solo piano ship inside the app, with another
  two hours available as an optional download. All human-made and licensed for redistribution;
  see `CREDITS.md`.
- Built-in ambient sounds (brown, pink, and white noise, rain) that need no account or network.
- A next-track button for whatever is playing.
- Optional long breaks every N pomodoros.
- Countdown dings: a soft tick each second for the last 10 seconds of every phase (haptics on
  iPhone and Watch, and a "10 seconds left" notification when the phone app is in the background).
- Optional guided breathing (box or star) for the first 30 to 120 seconds of each break, shown in
  the popover and in a small floating panel.
- Companion iPhone app with widget, and an Apple Watch app that mirrors the session.

YouTube Music works by embedding its web player in a hidden window and letting the timer press
play and pause for you; sign in once in that window and you stay signed in. Spotify works by
controlling the Spotify desktop app directly, so it needs the Spotify app installed and signed in.

Project status, decisions, and the issue log live in `CONTEXT.md`; the plan is in `docs/ROADMAP.md`.

## Requirements

- macOS 14 (Sonoma) or newer. Built and tested on macOS 26.
- Xcode 26 or newer (free, from the Mac App Store).
- A free Apple ID. No paid developer membership needed.

## Running it for the first time (no Xcode experience needed)

1. **Install Xcode** from the Mac App Store (search "Xcode"). It is big, 10+ GB, so start the
   download early. Open it once after installing and accept the license.

2. **Get the code.** In Terminal:

   ```bash
   git clone https://github.com/<your-github-user>/PomoTunes.git
   ```

   Or download the ZIP from GitHub and unzip it.

3. **Open the project.** Double-click `PomoTunes.xcodeproj`.

4. **Add your Apple ID to Xcode** (one time): Xcode menu → Settings → Accounts → "+" →
   Apple ID → sign in. Xcode creates a "Personal Team" for you automatically.

5. **Pick your team for both targets.** In the left sidebar click the blue "PomoTunes" project
   icon at the top. Under TARGETS, select **PomoTunes**, open the **Signing & Capabilities** tab,
   and choose your name "(Personal Team)" in the Team menu. Do the same for the
   **PomoTunesWidget** target. Xcode may say it is registering the bundle identifier; wait for it.

   If Xcode complains the bundle identifier is taken, change `com.brianyoung.pomotunes` to
   something with your own name in both targets (keep the widget's as `<yours>.widget`).

6. **Run.** Make sure the scheme at the top of the window says "PomoTunes" (not the widget), then
   press the ▶ Run button or ⌘R. A timer icon appears in the menu bar. There is no Dock icon.

   The first time, macOS may ask to allow notifications. Say yes if you want the phase-change
   banners.

7. **Add the widget.** Right-click the desktop → Edit Widgets… (or open Notification Center and
   click Edit Widgets). Search for "PomoTunes" and add the small or medium "Pomodoro Session"
   widget. If it is not listed, run the app once from Xcode first, and wait a minute; macOS
   indexes new widgets lazily.

## Using it

Click the timer in the menu bar.

1. **Session**: set Focus minutes, Break minutes, and how many Pomodoros. "Long break every"
   turns on a longer break after every Nth pomodoro.
2. **Breaks**: pick Box or Star breathing and how long; it starts automatically with each break.
3. **Music**: paste a link and press Add. Supported links:
   - YouTube Music songs, albums, and playlists (`music.youtube.com/...`)
   - Plain YouTube videos and playlists (`youtube.com/watch?v=...`, `youtu.be/...`,
     `youtube.com/playlist?list=...`). These play inside the YouTube Music player.
   - Spotify tracks, albums, and playlists (`open.spotify.com/...`). These play in the Spotify
     desktop app, which PomoTunes launches in the background if needed. The first time, macOS
     asks "PomoTunes wants access to control Spotify"; click OK. If you clicked Don't Allow,
     fix it in System Settings → Privacy & Security → Automation → PomoTunes.

   Saved links show up in the **Focus** and **Break** menus. "Pause the music" for Break means the
   focus music pauses during the break and resumes where it left off.
4. **Start Session.** The countdown appears in the menu bar and in the widget. Open the popover
   again for Pause, Skip, and Reset.

**Signing in to YouTube Music.** Click **Open Player** at the bottom of the popover and pick
YouTube Music. A normal browser-like window opens; sign in there like you would in Safari. You
can close that window afterwards and the music keeps playing. (Google sign-in works in this
embedded view; it was tested with the Safari user agent the app uses.) **Open Player → Spotify**
just brings the Spotify app to the front.

**Without signing in**, YouTube Music still plays individual songs and public playlists, with ads.

## Building from the command line

With Xcode installed:

```bash
scripts/build.sh
```

Add `--no-sign` for a compile-only check that doesn't need an Apple ID.

Without Xcode (Command Line Tools only), `scripts/build-without-xcode.sh` compiles just the app
(no widget) into `dist/PomoTunes.app` with ad-hoc signing. That is how the app was developed and
smoke-tested; it is not how you should run it day to day.

The Xcode project is generated from `project.yml` with [XcodeGen](https://github.com/yonaskolb/XcodeGen).
The generated `PomoTunes.xcodeproj` is committed, so you only need XcodeGen if you add files and
want to regenerate (`brew install xcodegen && xcodegen generate`).

## How it works

- `PomoCore/` is a Swift package shared by every Apple app (Mac now, iPhone and Watch later):
  the `PomodoroEngine` state machine (focus → break → focus … → finished), the `TimerState`
  snapshot, `SessionConfig`, link parsing, and App Group storage. It has unit tests
  (`cd PomoCore && swift test`).
- `PomoTunes/AppModel.swift` wires the engine to the Mac pieces: music players, notifications,
  and widget reloads.
- `PomoTunes/Music/WebPlayer.swift` wraps a `WKWebView` in its own always-alive window (one for
  focus music, one for break music). It uses Safari's user agent (YouTube Music rejects WebKit's
  default one) and a small JavaScript routine that re-asserts play/pause/repeat every couple of
  seconds, because the site occasionally ignores a single `play()`.
- `PomoTunes/Music/AmbientPlayer.swift` generates the built-in sounds with AVAudioEngine.
- `PomoTunes/Music/SpotifyAppPlayer.swift` drives the Spotify desktop app with Apple Events
  (play a URI, pause, resume, read the current track). Single tracks are looped by re-queuing
  them when Spotify moves on; albums and playlists get repeat turned on.
- `Shared/` is compiled into both the app and the widget: the `TimerState` model, the widget's
  view, and `AppGroup`, which reads the App Group ID back from the process's own code-signing
  entitlements. The entitlements use `$(TeamIdentifierPrefix)com.brianyoung.pomotunes`, so the
  group is automatically prefixed with whatever Team ID you sign with (macOS 15+ wants that), and
  both targets agree without you editing anything.
- `PomoTunesWidget/` is the WidgetKit extension. The countdown is `Text(timerInterval:)`, which
  counts down by itself, so the widget never needs per-second refreshes.

## Known limits

- Spotify needs the desktop app. If it isn't installed the session still runs, just silently.
- YouTube Music's page structure can change. If play/pause stops working, the selectors in
  `WebPlayer.swift` are the place to look.
- The widget only updates when the app is running (that is what writes the shared state).

## Sharing the app with other people

The free Personal Team cannot sign apps for distribution:

- **Mac App Store** requires the paid Apple Developer Program (US$99/year), plus App Review.
- **A download from your own website** also needs the paid program for Developer ID signing and
  notarization. Without it, macOS Gatekeeper blocks the app on other Macs, and the user has to
  go to System Settings → Privacy & Security → "Open Anyway" after the first launch attempt.
  You can still publish the source and a zip of the app on GitHub with those instructions.

For now the practical free option is: people clone the repo and run it from Xcode with their own
free Apple ID, exactly as described above.

## License

MIT. See `LICENSE`.
