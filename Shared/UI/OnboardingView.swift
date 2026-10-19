import PomoCore
import SwiftUI

/// First-launch walkthrough shared by the Mac popover and the iPhone app. Four short cards and a
/// "Try a 2-minute demo" button that runs two 45-second focus blocks around a 20-second break.
struct OnboardingView: View {
    var compact = false
    var onDemo: () -> Void
    var onDone: () -> Void
    @State private var page = 0

    private struct Card { var symbol: String; var title: String; var text: String; var accent: Color }
    private let cards: [Card] = [
        Card(symbol: "timer", title: "Work in rounds",
             text: "A pomodoro is a block of focus followed by a short break. Pick how long each is and how many you want, or tap a preset like 25 / 5 × 4. Breaks and the next round start on their own.",
             accent: Theme.accent(for: .focus)),
        Card(symbol: "music.note.list", title: "Music that follows the timer",
             text: "Built-in lo-fi and solo piano need nothing. YouTube Music plays in a hidden player: open it once from Open Player and sign in. Spotify plays through the Spotify app. Music pauses or switches when a break starts.",
             accent: Theme.accent(for: .focus)),
        Card(symbol: "wind", title: "Better breaks",
             text: "Turn on box or star breathing and each break opens with a minute of guided breaths. Add a long break every few rounds. Ten soft dings count down the last seconds of every phase so you can wrap up.",
             accent: Theme.accent(for: .shortBreak)),
        Card(symbol: "rectangle.on.rectangle", title: "Always in view",
             text: "The countdown lives in the menu bar on the Mac, on the lock screen and Dynamic Island on iPhone, and on your Apple Watch. Add the widget from your widget gallery for a glance at the whole session.",
             accent: Theme.accent(for: .finished)),
    ]

    var body: some View {
        VStack(spacing: compact ? 14 : 22) {
            TabView(selection: $page) {
                ForEach(Array(cards.enumerated()), id: \.offset) { i, card in
                    VStack(spacing: compact ? 10 : 16) {
                        ZStack {
                            Circle().fill(card.accent.opacity(0.15))
                            Image(systemName: card.symbol).font(.system(size: compact ? 30 : 44)).foregroundStyle(card.accent)
                        }
                        .frame(width: compact ? 72 : 110, height: compact ? 72 : 110)
                        Text(card.title).font(compact ? .headline : .title2.weight(.semibold))
                        Text(card.text)
                            .font(compact ? .callout : .body)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.horizontal, compact ? 4 : 24)
                    .tag(i)
                }
            }
            #if os(iOS)
            .tabViewStyle(.page(indexDisplayMode: .never))
            #else
            .tabViewStyle(.automatic)
            #endif
            .frame(minHeight: compact ? 230 : 360)

            HStack(spacing: 6) {
                ForEach(0..<cards.count, id: \.self) { i in
                    Circle().fill(i == page ? Color.primary : Color.secondary.opacity(0.3)).frame(width: 7, height: 7)
                }
            }

            VStack(spacing: 10) {
                if page < cards.count - 1 {
                    Button {
                        withAnimation { page += 1 }
                    } label: { Text("Next").frame(maxWidth: .infinity) }
                        .buttonStyle(.borderedProminent)
                        .tint(cards[page].accent)
                    Button("Skip", action: onDone).buttonStyle(.plain).foregroundStyle(.secondary).font(.callout)
                } else {
                    Button(action: onDemo) {
                        Label("Try a 2-minute demo", systemImage: "play.fill").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.accent(for: .focus))
                    Button("Set up my own session", action: onDone).buttonStyle(.plain).foregroundStyle(.secondary).font(.callout)
                }
            }
            .controlSize(.large)
        }
        .padding(compact ? 16 : 24)
    }
}

/// Remembers whether the intro has been seen (per device, per app).
enum Onboarding {
    private static let key = "onboardingSeen"
    static var seen: Bool {
        get { UserDefaults.standard.bool(forKey: key) }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }
}
