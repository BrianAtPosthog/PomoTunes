import PomoCore
import SwiftUI
import WidgetKit

struct SessionEntry: TimelineEntry {
    let date: Date
    let state: TimerState
}

/// Reads the shared TimerState and hands WidgetKit a tiny timeline. The countdown itself is
/// drawn with `Text(timerInterval:)`, which ticks on its own, so the only refreshes needed
/// are the ones the app requests on phase changes (WidgetCenter.reloadAllTimelines) plus
/// one entry at the phase end so a stale widget settles on 00:00 instead of going negative.
struct SessionProvider: TimelineProvider {
    func placeholder(in context: Context) -> SessionEntry {
        SessionEntry(date: Date(), state: .preview)
    }

    func getSnapshot(in context: Context, completion: @escaping (SessionEntry) -> Void) {
        completion(SessionEntry(date: Date(), state: context.isPreview ? .preview : TimerState.load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SessionEntry>) -> Void) {
        let now = Date()
        let state = TimerState.load()
        var entries = [SessionEntry(date: now, state: state)]
        var policy: TimelineReloadPolicy = .never
        if state.isRunning, let end = state.phaseEnd, end > now {
            var ended = state
            ended.isRunning = false
            ended.remainingSeconds = 0
            ended.phaseEnd = nil
            entries.append(SessionEntry(date: end, state: ended))
            policy = .after(end.addingTimeInterval(5))
        }
        completion(Timeline(entries: entries, policy: policy))
    }
}

struct PomoTunesWidget: Widget {
    let kind = "PomoTunesSessionWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: SessionProvider()) { entry in
            SessionWidgetView(state: entry.state, now: entry.date)
        }
        .configurationDisplayName("Pomodoro Session")
        .description("Time remaining, current phase, and how far through the session you are.")
        #if os(iOS)
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
        #else
        .supportedFamilies([.systemSmall, .systemMedium])
        #endif
    }
}

@main
struct PomoTunesWidgetBundle: WidgetBundle {
    var body: some Widget {
        PomoTunesWidget()
        #if os(iOS)
        SessionLiveActivity()
        #endif
    }
}
