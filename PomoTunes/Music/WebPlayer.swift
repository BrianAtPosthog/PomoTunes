import AppKit
import PomoCore
import WebKit

/// The embedded YouTube Music web player, living in its own window.
/// The window is created hidden and stays alive for the whole app lifetime, so audio keeps
/// playing whether or not the menu bar popover (or this window) is showing.
@MainActor
final class WebPlayer: NSObject, MusicPlayer, WKNavigationDelegate, WKUIDelegate {
    /// Safari's user agent. YouTube Music refuses WebKit's default UA ("not optimized for your
    /// browser") and Google sign-in is happier with it too.
    static let safariUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15"

    let webView: WKWebView
    let window: NSWindow
    private(set) var pick: MusicPick?
    private(set) var nowPlaying = ""
    private(set) var lastStatus = "idle"
    var desiredPlaying = false
    var loopSingleTrack = true
    private var pageLoaded = false

    init(title: String) {
        let config = WKWebViewConfiguration()
        config.mediaTypesRequiringUserActionForPlayback = []   // let the timer start playback
        config.websiteDataStore = .default()                   // persistent cookies = stay signed in
        config.preferences.isElementFullscreenEnabled = false
        webView = WKWebView(frame: NSRect(x: 0, y: 0, width: 1024, height: 700), configuration: config)
        webView.customUserAgent = Self.safariUserAgent
        webView.allowsBackForwardNavigationGestures = true

        window = NSWindow(contentRect: webView.frame,
                          styleMask: [.titled, .closable, .miniaturizable, .resizable],
                          backing: .buffered, defer: false)
        window.title = title
        window.isReleasedWhenClosed = false   // closing just hides; audio continues
        window.contentView = webView
        window.center()
        window.setFrameAutosaveName("WebPlayer-\(title)")
        super.init()
        webView.navigationDelegate = self
        webView.uiDelegate = self
    }

    /// Loads the pick if it isn't already loaded (so pausing/resuming keeps the position).
    func load(_ newPick: MusicPick?) {
        guard let newPick else { return }
        if pick?.url == newPick.url, pageLoaded { return }
        pick = newPick
        pageLoaded = false
        nowPlaying = ""
        webView.load(URLRequest(url: newPick.url))
    }

    /// Opens YouTube Music's home page so the user can sign in or browse.
    func openHome() {
        if webView.url == nil { webView.load(URLRequest(url: MusicProvider.youtubeMusic.homeURL)) }
        show()
    }

    func show() {
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func hide() { window.orderOut(nil) }

    /// Scales the page's <video> volume relative to whatever the user set in YouTube Music,
    /// remembering the user's level on the first call and restoring it at scale 1.
    func setVolumeScale(_ scale: Float) {
        let s = max(0, min(1, scale))
        let js = """
        (function(){ var v = document.querySelector('video'); if (!v) return 'no-video';
          if (window.__ptBaseVolume === undefined) window.__ptBaseVolume = v.volume;
          var base = window.__ptBaseVolume;
          if (\(s) >= 0.999) { v.volume = base; window.__ptBaseVolume = undefined; return 'restored'; }
          v.volume = base * \(s); return 'scaled'; })()
        """
        webView.evaluateJavaScript(js) { _, _ in }
    }

    func skipTrack() {
        webView.evaluateJavaScript("(function(){var b=document.querySelector('.next-button.ytmusic-player-bar, tp-yt-paper-icon-button.next-button'); if(b){b.click(); return 'next'} return 'no-next'})()") { _, _ in }
    }

    /// Re-asserts the desired play/pause (and repeat) state. Called on every phase change and
    /// again every couple of seconds, because the sites sometimes ignore a single play() call.
    func reconcile() {
        guard let pick, pageLoaded else { return }
        webView.evaluateJavaScript(script(for: pick)) { [weak self] result, _ in
            guard let self, let text = result as? String else { return }
            MainActor.assumeIsolated {
                let parts = text.components(separatedBy: "|")
                self.lastStatus = parts.first ?? ""
                if parts.count > 1 { self.nowPlaying = parts[1].trimmingCharacters(in: .whitespaces) }
            }
        }
    }

    private func script(for pick: MusicPick) -> String {
        let play = desiredPlaying ? "true" : "false"
        switch pick.provider {
        case .youtubeMusic:
            // Repeat one for single songs so they loop for the whole pomodoro; repeat all for lists.
            let repeatLabel = pick.isSingleTrack ? (loopSingleTrack ? "Repeat one" : "") : "Repeat all"
            return """
            (function () {
              var want = \(play);
              var v = document.querySelector('video');
              var titleEl = document.querySelector('.title.ytmusic-player-bar');
              var title = titleEl ? titleEl.textContent.trim() : '';
              var bar = document.querySelector('#play-pause-button');
              // On playlist/album pages nothing is queued until the page's own Play button is
              // pressed: the <video> exists but has no source, and play() on it does nothing.
              var loaded = !!(v && v.currentSrc);
              if (!loaded) {
                if (!want) return 'idle|' + title;
                var pagePlay = document.querySelector('ytmusic-play-button-renderer')
                  || Array.prototype.find.call(document.querySelectorAll('ytmusic-responsive-header-renderer button, ytmusic-detail-header-renderer button'),
                       function (b) { return /^play/i.test(b.getAttribute('aria-label') || b.textContent.trim()); });
                if (pagePlay) { pagePlay.click(); return 'started-page|' + title; }
                if (bar) { bar.click(); return 'started-bar|' + title; }
                return 'nothing-to-play|' + title;
              }
              if (want) {
                if (v.paused) {
                  if (bar && bar.title === 'Play') bar.click(); else v.play().catch(function(){});
                  return 'play|' + title;
                }
                var wantRepeat = '\(repeatLabel)';
                var r = document.querySelector('.repeat.ytmusic-player-bar');
                if (wantRepeat && r && (r.getAttribute('aria-label') || r.title) !== wantRepeat) { r.click(); return 'repeat|' + title; }
                return 'playing|' + title;
              }
              if (!v.paused) {
                if (bar && bar.title === 'Pause') bar.click(); else v.pause();
                return 'pause|' + title;
              }
              return 'paused|' + title;
            })()
            """
        case .spotify, .ambient, .library:
            return "'unsupported|'"   // handled by SpotifyAppPlayer / AmbientPlayer
        }
    }

    // MARK: WKNavigationDelegate / WKUIDelegate

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        pageLoaded = true
        // Give the single-page app a moment to build its player, then push our state.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in self?.reconcile() }
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        lastStatus = "load-failed"
    }

    /// Sign-in and "open in new window" links: keep everything in this one web view.
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = navigationAction.request.url { webView.load(URLRequest(url: url)) }
        return nil
    }
}
