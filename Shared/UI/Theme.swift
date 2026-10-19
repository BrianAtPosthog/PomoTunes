import PomoCore
import SwiftUI

/// The shared look: one accent per phase, rounded numerals, a ring for progress.
enum Theme {
    static func accent(for phase: Phase) -> Color {
        switch phase {
        case .focus, .idle: return Color(red: 0.98, green: 0.52, blue: 0.20)   // warm orange
        case .shortBreak, .longBreak: return Color(red: 0.15, green: 0.68, blue: 0.68)   // teal
        case .finished: return Color(red: 0.25, green: 0.72, blue: 0.40)       // green
        }
    }

    /// Window/widget background that follows light and dark mode on every platform.
    static var background: Color {
        #if os(macOS)
        Color(nsColor: .windowBackgroundColor)
        #elseif os(watchOS)
        Color.black
        #else
        Color(uiColor: .systemBackground)
        #endif
    }

    static func countdownFont(size: CGFloat) -> Font {
        .system(size: size, weight: .light, design: .rounded)
    }
}

/// A circular progress ring with the content (usually the countdown) in the middle.
struct ProgressRing<Content: View>: View {
    var progress: Double
    var accent: Color
    var lineWidth: CGFloat = 10
    @ViewBuilder var content: () -> Content

    var body: some View {
        ZStack {
            Circle()
                .stroke(accent.opacity(0.18), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.001, min(1, progress)))
                .stroke(accent, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.linear(duration: 1), value: progress)
            content()
        }
        .padding(lineWidth / 2)
    }
}

/// Small pill, e.g. "Paused".
struct Pill: View {
    var text: String
    var body: some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(.quaternary, in: Capsule())
    }
}

/// One dot per pomodoro: filled = done, half = current, faint = upcoming.
struct PomodoroDots: View {
    var current: Int
    var total: Int
    var phase: Phase
    var accent: Color
    var size: CGFloat = 8

    var body: some View {
        HStack(spacing: size * 0.75) {
            ForEach(1...max(total, 1), id: \.self) { i in
                Circle()
                    .fill(fill(for: i))
                    .frame(width: size, height: size)
            }
        }
    }

    private func fill(for i: Int) -> Color {
        if phase == .finished || i < current { return accent }
        if i == current { return phase.isBreak ? accent : accent.opacity(0.45) }
        return Color.secondary.opacity(0.25)
    }
}
