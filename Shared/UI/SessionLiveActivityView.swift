#if os(iOS)
import ActivityKit
import PomoCore
import SwiftUI
import WidgetKit

/// Lock screen + Dynamic Island presentation of a running session.
struct SessionLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: SessionActivityAttributes.self) { context in
            LockScreenSessionView(state: context.state)
                .activityBackgroundTint(Color.black.opacity(0.6))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let s = context.state
            let accent = Theme.accent(for: s.phase)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 4) {
                        Image(systemName: s.phase.symbolName)
                        Text(s.phase.title)
                    }
                    .font(.subheadline.weight(.semibold)).foregroundStyle(accent)
                    .fixedSize()
                    .padding(.leading, 6).padding(.top, 6)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text("\(s.currentPomodoro)/\(s.totalPomodoros)")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                        .fixedSize()
                        .padding(.trailing, 6).padding(.top, 6)
                }
                DynamicIslandExpandedRegion(.center) {
                    countdown(s, font: .system(size: 40, weight: .light, design: .rounded))
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack(spacing: 12) {
                        progress(s, accent: accent)
                        Button(intent: TogglePauseIntent()) {
                            Image(systemName: s.isRunning ? "pause.fill" : "play.fill")
                        }
                        .tint(accent)
                        Button(intent: SkipPhaseIntent()) { Image(systemName: "forward.end.fill") }
                            .tint(.secondary)
                    }
                    .buttonStyle(.bordered)
                    .padding(.horizontal, 4)
                }
            } compactLeading: {
                Image(systemName: s.phase.symbolName).foregroundStyle(accent)
            } compactTrailing: {
                countdown(s, font: .caption.monospacedDigit())
                    .frame(maxWidth: 52)
            } minimal: {
                Image(systemName: s.isRunning ? s.phase.symbolName : "pause.fill").foregroundStyle(accent)
            }
        }
    }

    @ViewBuilder private func countdown(_ s: SessionActivityAttributes.ContentState, font: Font) -> some View {
        if s.isRunning, let end = s.phaseEnd {
            Text(timerInterval: Date()...end, countsDown: true)
                .font(font).monospacedDigit().multilineTextAlignment(.center)
        } else {
            Text(formatClock(s.remainingSeconds)).font(font).monospacedDigit()
        }
    }

    @ViewBuilder private func progress(_ s: SessionActivityAttributes.ContentState, accent: Color) -> some View {
        if s.isRunning, let start = s.phaseStart, let end = s.phaseEnd {
            ProgressView(timerInterval: start...end, countsDown: false, label: { EmptyView() }, currentValueLabel: { EmptyView() })
                .tint(accent)
        } else {
            ProgressView(value: s.phaseDuration > 0 ? 1 - Double(s.remainingSeconds) / Double(s.phaseDuration) : 0).tint(accent)
        }
    }
}

struct LockScreenSessionView: View {
    let state: SessionActivityAttributes.ContentState
    private var accent: Color { Theme.accent(for: state.phase) }

    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Label(state.phase.title, systemImage: state.phase.symbolName)
                        .font(.headline).foregroundStyle(accent)
                    if !state.isRunning {
                        Text("Paused").font(.caption2.weight(.semibold))
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(.white.opacity(0.15), in: Capsule())
                    }
                }
                if state.isRunning, let end = state.phaseEnd {
                    Text(timerInterval: Date()...end, countsDown: true)
                        .font(.system(size: 36, weight: .light, design: .rounded)).monospacedDigit()
                        .multilineTextAlignment(.leading)
                } else {
                    Text(formatClock(state.remainingSeconds))
                        .font(.system(size: 36, weight: .light, design: .rounded)).monospacedDigit()
                }
                HStack(spacing: 8) {
                    Text(state.taskTitle.isEmpty ? "Pomodoro \(state.currentPomodoro) of \(state.totalPomodoros)" : state.taskTitle)
                        .lineLimit(1)
                    if !state.nowPlaying.isEmpty {
                        Text("·")
                        Label(state.nowPlaying, systemImage: "music.note").lineLimit(1)
                    }
                }
                .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            VStack(spacing: 8) {
                Button(intent: TogglePauseIntent()) {
                    Image(systemName: state.isRunning ? "pause.fill" : "play.fill").frame(width: 22)
                }
                .tint(accent)
                Button(intent: SkipPhaseIntent()) {
                    Image(systemName: "forward.end.fill").frame(width: 22)
                }
                .tint(.secondary)
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(16)
    }
}
#endif
