import PomoCore
import SwiftUI

/// Where a break's guided breathing stands right now. Pure function of the timer state and config,
/// so every screen (Mac, iPhone, Watch) agrees without extra messages.
struct BreathingWindow: Equatable {
    var style: BreathingStyle
    var start: Date
    var totalSeconds: Int

    var end: Date { start.addingTimeInterval(Double(totalSeconds)) }

    /// Non-nil while a break is running and still inside its breathing window.
    static func current(state: TimerState, style: BreathingStyle?, seconds: Int, now: Date = Date()) -> BreathingWindow? {
        guard let style, state.phase.isBreak, state.isRunning, let start = state.phaseStart else { return nil }
        let window = BreathingWindow(style: style, start: start, totalSeconds: min(seconds, state.phaseDuration))
        return now < window.end ? window : nil
    }
}

/// Animated box / star breathing guide. Drives itself from the clock, so it needs no timer.
struct BreathingView: View {
    var window: BreathingWindow
    var accent: Color = Theme.accent(for: .shortBreak)
    var compact = false
    var onSkip: (() -> Void)?

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30)) { context in
            let t = max(0, context.date.timeIntervalSince(window.start))
            let frame = BreathingFrame(style: window.style, elapsed: t)
            VStack(spacing: compact ? 6 : 14) {
                GeometryReader { geo in
                    let size = min(geo.size.width, geo.size.height)
                    let origin = CGPoint(x: (geo.size.width - size) / 2, y: (geo.size.height - size) / 2)
                    let rect = CGRect(origin: origin, size: CGSize(width: size, height: size))
                    let dot = frame.dot(in: rect)
                    ZStack {
                        BreathingShape(style: window.style)
                            .stroke(accent.opacity(0.2), style: StrokeStyle(lineWidth: compact ? 3 : 5, lineCap: .round, lineJoin: .round))
                        BreathingShape(style: window.style)
                            .trim(from: 0, to: frame.pathProgress)
                            .stroke(accent, style: StrokeStyle(lineWidth: compact ? 3 : 5, lineCap: .round, lineJoin: .round))
                        Circle()
                            .fill(accent.opacity(0.18))
                            .frame(width: size * (0.3 + 0.32 * frame.lungs), height: size * (0.3 + 0.32 * frame.lungs))
                        VStack(spacing: 2) {
                            Text(frame.cue)
                                .font(compact ? .footnote.weight(.semibold) : .title3.weight(.semibold))
                            Text("\(frame.secondsLeftInStep)")
                                .font(compact ? .caption2 : .caption)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                        Circle()
                            .fill(accent)
                            .frame(width: compact ? 10 : 16, height: compact ? 10 : 16)
                            .position(dot)
                    }
                    .frame(width: rect.width, height: rect.height)
                    .offset(x: origin.x, y: origin.y)
                }
                .aspectRatio(1, contentMode: .fit)
                .padding(compact ? 8 : 14)

                if !compact {
                    let left = max(0, Int(window.end.timeIntervalSince(context.date).rounded(.up)))
                    HStack {
                        Text("\(window.style.title) · \(formatClock(left)) left")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        if let onSkip {
                            Button("Skip", action: onSkip).buttonStyle(.plain).font(.caption).foregroundStyle(accent)
                        }
                    }
                }
            }
        }
    }
}

/// Everything the view needs for one instant of the exercise.
struct BreathingFrame {
    var cue: String
    var secondsLeftInStep: Int
    /// 0 = empty lungs, 1 = full.
    var lungs: Double
    /// How much of the shape's outline has been traced this lap (0...1).
    var pathProgress: Double
    private var dotUnit: CGPoint

    func dot(in rect: CGRect) -> CGPoint {
        CGPoint(x: rect.minX + dotUnit.x * rect.width, y: rect.minY + dotUnit.y * rect.height)
    }

    init(style: BreathingStyle, elapsed: TimeInterval) {
        let segments = BreathingShape.segments(for: style)
        let lapSeconds = segments.reduce(0.0) { $0 + $1.seconds }
        let inLap = elapsed.truncatingRemainder(dividingBy: lapSeconds)
        var acc = 0.0
        var found = segments[0]
        var fraction = 0.0
        var traced = 0.0
        for seg in segments {
            if inLap < acc + seg.seconds {
                found = seg
                fraction = (inLap - acc) / seg.seconds
                break
            }
            acc += seg.seconds
            traced += seg.pathLength
        }
        cue = found.cue
        secondsLeftInStep = max(1, Int((found.seconds - (inLap - acc)).rounded(.up)))
        switch found.kind {
        case .inhale: lungs = fraction
        case .exhale: lungs = 1 - fraction
        case .holdFull: lungs = 1
        case .holdEmpty: lungs = 0
        }
        pathProgress = (traced + found.pathLength * fraction) / BreathingShape.totalLength(for: style)
        let p0 = found.from, p1 = found.to
        dotUnit = CGPoint(x: p0.x + (p1.x - p0.x) * fraction, y: p0.y + (p1.y - p0.y) * fraction)
    }
}

/// The square or five-pointed star the dot travels around, in unit coordinates.
struct BreathingShape: Shape {
    var style: BreathingStyle

    enum Kind { case inhale, exhale, holdFull, holdEmpty }
    struct Segment {
        var cue: String; var seconds: Double; var kind: Kind
        var from: CGPoint; var to: CGPoint
        var pathLength: Double { hypot(to.x - from.x, to.y - from.y) }
    }

    static func vertices(for style: BreathingStyle) -> [CGPoint] {
        switch style {
        case .box:
            return [CGPoint(x: 0.15, y: 0.85), CGPoint(x: 0.15, y: 0.15), CGPoint(x: 0.85, y: 0.15), CGPoint(x: 0.85, y: 0.85)]
        case .star:
            // 10-point outline of a five-pointed star, starting at the top point, going clockwise.
            return (0..<10).map { i in
                let angle = -Double.pi / 2 + Double(i) * Double.pi / 5
                let r = i % 2 == 0 ? 0.44 : 0.18
                return CGPoint(x: 0.5 + r * cos(angle), y: 0.5 + r * sin(angle))
            }
        }
    }

    static func segments(for style: BreathingStyle) -> [Segment] {
        let v = vertices(for: style)
        switch style {
        case .box:
            // Up: breathe in. Across: hold. Down: breathe out. Back: hold.
            return [Segment(cue: "Breathe in", seconds: 4, kind: .inhale, from: v[0], to: v[1]),
                    Segment(cue: "Hold", seconds: 4, kind: .holdFull, from: v[1], to: v[2]),
                    Segment(cue: "Breathe out", seconds: 4, kind: .exhale, from: v[2], to: v[3]),
                    Segment(cue: "Hold", seconds: 4, kind: .holdEmpty, from: v[3], to: v[0])]
        case .star:
            // Each point: breathe in along one edge, pause at the point, breathe out along the next.
            var result: [Segment] = []
            for k in 0..<5 {
                let a = v[(2 * k) % 10], b = v[(2 * k + 1) % 10], c = v[(2 * k + 2) % 10]
                result.append(Segment(cue: "Breathe in", seconds: 4, kind: .inhale, from: a, to: b))
                result.append(Segment(cue: "Hold", seconds: 1, kind: .holdFull, from: b, to: b))
                result.append(Segment(cue: "Breathe out", seconds: 4, kind: .exhale, from: b, to: c))
                result.append(Segment(cue: "Hold", seconds: 1, kind: .holdEmpty, from: c, to: c))
            }
            return result
        }
    }

    static func totalLength(for style: BreathingStyle) -> Double {
        segments(for: style).reduce(0) { $0 + $1.pathLength }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let pts = Self.vertices(for: style).map { CGPoint(x: rect.minX + $0.x * rect.width, y: rect.minY + $0.y * rect.height) }
        guard let first = pts.first else { return path }
        path.move(to: first)
        for p in pts.dropFirst() { path.addLine(to: p) }
        path.closeSubpath()
        return path
    }
}
