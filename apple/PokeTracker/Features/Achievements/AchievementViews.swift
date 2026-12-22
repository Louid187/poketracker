import SwiftData
import SwiftUI

/// The metal of a tier: bronze, silver, gold, then gem colours. Grey while locked.
enum MedalStyle {
    static func colors(tier: Int) -> [Color] {
        switch tier {
        case ..<1: [Color(white: 0.55), Color(white: 0.35)]
        case 1: [Color(red: 0.93, green: 0.67, blue: 0.45), Color(red: 0.60, green: 0.34, blue: 0.17)]
        case 2: [Color(red: 0.92, green: 0.94, blue: 0.97), Color(red: 0.52, green: 0.57, blue: 0.64)]
        case 3: [Color(red: 1.00, green: 0.88, blue: 0.42), Color(red: 0.82, green: 0.55, blue: 0.08)]
        case 4: [Color(red: 0.45, green: 0.93, blue: 0.72), Color(red: 0.04, green: 0.50, blue: 0.38)]
        case 5: [Color(red: 0.50, green: 0.80, blue: 1.00), Color(red: 0.10, green: 0.32, blue: 0.80)]
        case 6: [Color(red: 0.85, green: 0.62, blue: 1.00), Color(red: 0.42, green: 0.14, blue: 0.78)]
        default: [Color(red: 1.00, green: 0.60, blue: 0.75), Color(red: 0.80, green: 0.10, blue: 0.35)]
        }
    }
}

/// A round medal with the achievement's symbol; the ring shows the way to the next tier.
struct MedalView: View {
    let achievement: Achievement
    var size: CGFloat = 84
    var showsProgress = true

    var body: some View {
        let colors = MedalStyle.colors(tier: achievement.tier)
        ZStack {
            Circle().fill(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing))
            Circle()
                .strokeBorder(LinearGradient(colors: colors.reversed(), startPoint: .topLeading, endPoint: .bottomTrailing),
                              lineWidth: size * 0.07)
            Image(systemName: achievement.symbol)
                .font(.system(size: size * 0.38, weight: .bold))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.35), radius: 1, y: 1)
        }
        .padding(size * 0.08)
        .overlay {
            if showsProgress && !achievement.isComplete {
                Circle().stroke(.fill.tertiary, lineWidth: size * 0.05)
                Circle()
                    .trim(from: 0, to: achievement.progress)
                    .stroke(MedalStyle.colors(tier: achievement.tier + 1)[0],
                            style: StrokeStyle(lineWidth: size * 0.05, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
        }
        .frame(width: size, height: size)
        .opacity(achievement.tier == 0 ? 0.6 : 1)
    }
}

/// All achievements with their medals and progress.
struct AchievementsView: View {
    @Query private var records: [CaughtRecord]
    @Query private var hunts: [Hunt]
    @Query private var profiles: [GameProfile]
    @Query private var wishes: [Wish]
    @Query private var cards: [BingoCard]

    var body: some View {
        let list = Achievements.all(records: records, hunts: hunts, profiles: profiles, wishes: wishes, cards: cards)
        let done = list.reduce(0) { $0 + $1.tier }, total = list.reduce(0) { $0 + $1.goals.count }
        ScrollView {
            VStack(spacing: 6) {
                Text("\(done) / \(total)").font(.title.bold().monospacedDigit())
                ProgressView(value: Double(done), total: Double(total)).tint(.yellow)
            }
            .padding(.bottom, 8)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12)], spacing: 12) {
                ForEach(list) { a in
                    VStack(spacing: 8) {
                        MedalView(achievement: a)
                        Text(a.title).font(.headline)
                        Text(a.status)
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                        HStack(spacing: 4) {
                            ForEach(a.goals.indices, id: \.self) { i in
                                Circle()
                                    .fill(i < a.tier ? MedalStyle.colors(tier: i + 1)[1] : Color.secondary.opacity(0.25))
                                    .frame(width: 7, height: 7)
                            }
                        }
                    }
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, minHeight: 176)
                    .padding(10)
                    .background(.fill.tertiary, in: RoundedRectangle(cornerRadius: 16))
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(a.title), \(a.status), \(a.tier) of \(a.goals.count)")
                }
            }
        }
        .contentMargins(16, for: .scrollContent)
        .themed()
        .pageTitle("Achievements")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Full-screen moment for newly reached tiers: medal, confetti and haptics. Tap to go on.
struct AchievementCelebration: View {
    let achievements: [Achievement]
    let onDone: () -> Void
    @State private var index = 0
    @State private var shown = false
    @State private var closing = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let a = achievements[min(index, achievements.count - 1)]
        ZStack {
            Rectangle().fill(.black.opacity(0.7)).ignoresSafeArea()
            if !reduceMotion { ConfettiView().id(index).ignoresSafeArea().allowsHitTesting(false) }
            VStack(spacing: 18) {
                MedalView(achievement: a, size: 190, showsProgress: false)
                    .shadow(color: MedalStyle.colors(tier: a.tier)[0].opacity(0.8), radius: 30)
                    .scaleEffect(shown || reduceMotion ? 1 : 0.2)
                    .rotation3DEffect(.degrees(shown || reduceMotion ? 0 : 540), axis: (x: 0, y: 1, z: 0))
                VStack(spacing: 6) {
                    Text(a.title).font(.largeTitle.bold())
                    Text(a.reachedLabel(a.tier)).font(.title3)
                    if achievements.count > 1 {
                        Text("\(index + 1) / \(achievements.count)").font(.subheadline.monospacedDigit()).opacity(0.7)
                    }
                }
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .opacity(shown ? 1 : 0)
            }
            .padding()
        }
        .contentShape(Rectangle())
        .opacity(closing ? 0 : 1)
        .allowsHitTesting(!closing)
        .onTapGesture { advance() }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { advance() }
        .task(id: index) {
            withAnimation(.spring(duration: 0.9, bounce: 0.35)) { shown = true }
            await Self.haptics()
        }
    }

    private func advance() {
        if index + 1 < achievements.count {
            shown = false
            index += 1
        } else {
            // Taps go through to the app at once; the view leaves when it has faded out.
            withAnimation(.easeOut(duration: 0.25)) { closing = true } completion: { onDone() }
        }
    }

    /// Three rising taps while the medal spins in, then a success thump.
    @MainActor private static func haptics() async {
        #if os(iOS)
        let impact = UIImpactFeedbackGenerator(style: .rigid)
        impact.prepare()
        for strength in [0.4, 0.65, 0.9] {
            impact.impactOccurred(intensity: strength)
            try? await Task.sleep(for: .milliseconds(170))
            if Task.isCancelled { return }
        }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        #endif
    }
}

/// Falling confetti for about four seconds.
struct ConfettiView: View {
    private struct Piece {
        let x, delay, speed, drift, spin, size: Double
        let color: Color
    }

    @State private var start = Date()
    private let pieces: [Piece] = (0..<90).map { _ in
        Piece(x: .random(in: 0...1), delay: .random(in: 0...0.9), speed: .random(in: 0.35...0.75),
              drift: .random(in: -40...40), spin: .random(in: 2...7), size: .random(in: 6...12),
              color: [.yellow, .orange, .pink, .mint, .cyan, .purple].randomElement()!)
    }

    var body: some View {
        TimelineView(.animation) { timeline in
            let t = timeline.date.timeIntervalSince(start)
            Canvas { context, size in
                guard t < 5 else { return }
                for p in pieces {
                    let life = t - p.delay
                    guard life > 0 else { continue }
                    let y = -20 + life * p.speed * size.height
                    guard y < size.height + 20 else { continue }
                    var c = context
                    c.translateBy(x: p.x * size.width + sin(life * 3) * p.drift, y: y)
                    c.rotate(by: .radians(life * p.spin))
                    c.fill(Path(CGRect(x: -p.size / 2, y: -p.size / 4, width: p.size, height: p.size / 2 * abs(cos(life * p.spin)) + 1)),
                           with: .color(p.color))
                }
            }
        }
    }
}

/// Checks for newly reached achievements when catches change, after hunting, and on launch.
struct AchievementPrompts: ViewModifier {
    let defaults: UserDefaults
    @Environment(\.modelContext) private var context
    @Query private var records: [CaughtRecord]
    @State private var reached: [Achievement] = []

    func body(content: Content) -> some View {
        content
            .overlay {
                if !reached.isEmpty {
                    AchievementCelebration(achievements: reached) { reached = [] }
                        .transition(.opacity)
                }
            }
            .onChange(of: reached.isEmpty) { _, empty in TrashUndo.shared.isCovered = !empty }
            .task(id: records.count) { await checkWhenVisible() }
            .onReceive(NotificationCenter.default.publisher(for: Achievements.checkNotification)) { _ in
                Task { await checkWhenVisible() }
            }
    }

    /// Waits until no sheet or alert covers the app: the celebration would play behind it.
    private func checkWhenVisible() async {
        repeat {
            try? await Task.sleep(for: .milliseconds(900))
            if Task.isCancelled { return }
        } while Self.isCovered
        check()
    }

    private static var isCovered: Bool {
        #if os(macOS)
        NSApp.windows.contains { $0.attachedSheet != nil }
        #else
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
            .contains { $0.rootViewController?.presentedViewController != nil }
        #endif
    }

    private func check() {
        let new = Achievements.newlyReached(Self.current(context), defaults: defaults)
        if !new.isEmpty { withAnimation { reached += new } }
    }

    static func current(_ context: ModelContext) -> [Achievement] {
        Achievements.all(records: (try? context.fetch(FetchDescriptor<CaughtRecord>())) ?? [],
                         hunts: (try? context.fetch(FetchDescriptor<Hunt>())) ?? [],
                         profiles: (try? context.fetch(FetchDescriptor<GameProfile>())) ?? [],
                         wishes: (try? context.fetch(FetchDescriptor<Wish>())) ?? [],
                         cards: (try? context.fetch(FetchDescriptor<BingoCard>())) ?? [])
    }
}

extension View {
    func achievementPrompts(_ defaults: UserDefaults) -> some View { modifier(AchievementPrompts(defaults: defaults)) }
}
