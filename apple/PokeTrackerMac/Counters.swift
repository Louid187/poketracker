import AppKit
import SwiftData
import SwiftUI

/// The hunt the counters show: the chosen one while it can be counted, else the one being hunted.
enum CounterHunt {
    static func pick(_ hunts: [Hunt], chosen: String) -> Hunt? {
        let open = hunts.filter { $0.isActive && !$0.isOnHold }
        return open.first { $0.id.uuidString == chosen } ?? AppTheme.currentHunt(in: open)
    }
}

/// The count of the hunt in the menu bar.
struct MenuBarLabel: View {
    @Query(filter: #Predicate<Hunt> { $0.completedAt == nil }) private var hunts: [Hunt]
    @AppStorage(MacSettings.huntKey) private var chosen = ""

    var body: some View {
        if let hunt = CounterHunt.pick(hunts, chosen: chosen) {
            HStack {
                Image(systemName: "sparkles")
                Text(Format.number(hunt.encounters)).monospacedDigit()
            }
            .accessibilityLabel("\(hunt.title), \(hunt.encounters)")
        } else {
            Image(systemName: "sparkles").accessibilityLabel("PokeTracker")
        }
    }
}

/// Count, +1 and timer of one hunt; the same in the floating window and under the menu bar.
struct CounterView: View {
    let floating: Bool
    @Query(filter: #Predicate<Hunt> { $0.completedAt == nil }, sort: \Hunt.startedAt, order: .reverse) private var hunts: [Hunt]
    @AppStorage(MacSettings.huntKey) private var chosen = ""
    @AppStorage(AreaTaps.key) private var tapsRaw = ""
    @Environment(\.modelContext) private var context
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(spacing: 10) {
            if let hunt = CounterHunt.pick(hunts, chosen: chosen) {
                header(hunt)
                Text(Format.number(hunt.encounters))
                    .font(.system(size: 44, weight: .bold, design: .rounded).monospacedDigit())
                    .contentTransition(.numericText(value: Double(hunt.encounters)))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                if hunt.isArea { slots(hunt) } else { plusMinus(hunt) }
                timer(hunt)
            } else {
                ContentUnavailableView("No Hunts", systemImage: "scope").frame(height: 150)
            }
            if !floating {
                Divider()
                HStack {
                    Button("Open PokeTracker") { openMain() }
                    Spacer()
                    Button { FloatingCounter.shared.toggle() } label: {
                        Label("Floating Counter", systemImage: FloatingCounter.shared.isShown ? "pip.exit" : "pip.enter").labelStyle(.iconOnly)
                    }
                    .help("Floating Counter")
                    Button { NSApp.terminate(nil) } label: { Label("Quit", systemImage: "power").labelStyle(.iconOnly) }.help("Quit")
                }
                .buttonStyle(.borderless)
            }
        }
        .padding(14)
        .frame(width: 250)
        .modifier(AppThemeModifier())
    }

    private func header(_ hunt: Hunt) -> some View {
        HStack(spacing: 8) {
            SpriteView(id: hunt.pokemonID).frame(width: 40, height: 40)
            Menu {
                Picker("Hunt", selection: $chosen) {
                    Text("Current Hunt").tag("")
                    ForEach(hunts.filter { !$0.isOnHold }) { Text($0.title).tag($0.id.uuidString) }
                }
                .pickerStyle(.inline)
                .labelsHidden()
                Button("Open Hunt") {
                    openMain()
                    AppRouter.shared.open(hunt)
                }
            } label: {
                VStack(alignment: .leading) {
                    Text(hunt.title).font(.headline).lineLimit(1)
                    Text(hunt.odds.label).font(.caption).foregroundStyle(.secondary)
                }
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            Spacer(minLength: 0)
        }
    }

    private func plusMinus(_ hunt: Hunt) -> some View {
        HStack {
            Button { change { hunt.addEncounters(-hunt.increment) } } label: {
                Image(systemName: "minus").fontWeight(.bold).frame(width: 30, height: 40)
            }
            .buttonStyle(.bordered)
            .disabled(hunt.phaseEncounters == 0)
            .accessibilityLabel("Minus \(hunt.increment)")
            Button { change { HuntCounting.add(to: hunt, in: context) } } label: {
                Text("+\(hunt.increment)").font(.system(size: 24, weight: .heavy, design: .rounded)).frame(maxWidth: .infinity, minHeight: 40)
            }
            .buttonStyle(.borderedProminent)
        }
    }

    private func slots(_ hunt: Hunt) -> some View {
        VStack(spacing: 8) {
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                    ForEach(hunt.slots.filter(\.isTarget) + hunt.slots.filter { !$0.isTarget }) { slot in
                        Button { change { HuntCounting.add(to: hunt, pokemonID: slot.pokemonID, in: context) } } label: {
                            VStack(spacing: 0) {
                                SpriteView(id: slot.pokemonID, shiny: slot.isTarget).frame(width: 40, height: 40)
                                Text(Format.number(slot.count)).font(.caption.bold().monospacedDigit())
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 4)
                            .background(.fill.tertiary, in: RoundedRectangle(cornerRadius: 8))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(Pokedex.shared.name(slot.pokemonID)), \(slot.count)")
                    }
                }
            }
            .frame(height: hunt.slots.count > 3 ? 142 : 68)
            Button("Undo", systemImage: "arrow.uturn.backward") {
                var taps = taps
                guard let last = taps.takeBack(in: hunt) else { return }
                tapsRaw = FilterStore.encode(taps)
                change { hunt.tap(last.pokemonID, by: -last.count) }
            }
            .disabled(taps.last(hunt) == nil)
        }
    }

    private var taps: AreaTaps { FilterStore.decode(tapsRaw, as: AreaTaps.self) ?? AreaTaps() }

    private func timer(_ hunt: Hunt) -> some View {
        Button {
            change { if hunt.isTimerRunning { hunt.pauseTimer() } else { hunt.startTimer() } }
        } label: {
            TimelineView(.periodic(from: .now, by: 1)) { tick in
                Label(Format.duration(hunt.elapsed(at: tick.date)), systemImage: hunt.isTimerRunning ? "pause.fill" : "play.fill")
                    .monospacedDigit()
                    .frame(maxWidth: .infinity)
            }
        }
        .buttonStyle(.bordered)
        .accessibilityLabel(hunt.isTimerRunning ? "Pause Timer" : "Start Timer")
    }

    private func change(_ action: () -> Void) {
        withAnimation(.snappy, action)
        try? context.save()
        NotificationCenter.default.post(name: Achievements.checkNotification, object: nil)
    }

    private func openMain() {
        openWindow(id: "main")
        NSApp.activate()
    }
}

/// A small window above all others. Clicks in it leave the app you play or record in active.
@MainActor @Observable
final class FloatingCounter {
    static let shared = FloatingCounter()
    private static let key = "floatingCounter"
    private(set) var isShown = false
    @ObservationIgnored private var panel: NSPanel?
    @ObservationIgnored private var closing: NSObjectProtocol?

    /// Opens it again if it was open when the app was quit.
    func restore() { if UserDefaults.standard.bool(forKey: Self.key) { show() } }
    func toggle() { if isShown { hide() } else { show() } }

    func hide() {
        panel?.orderOut(nil)
        set(false)
    }

    func show() {
        let panel = panel ?? make(MacRoot { _ in CounterView(floating: true) })
        self.panel = panel
        panel.orderFrontRegardless()
        set(true)
    }

    private func set(_ shown: Bool) {
        isShown = shown
        UserDefaults.standard.set(shown, forKey: Self.key)
    }

    func make(_ content: some View) -> NSPanel {
        let host = NSHostingController(rootView: content)
        host.sizingOptions = .preferredContentSize
        let panel = NSPanel(contentViewController: host)
        panel.styleMask = [.titled, .closable, .nonactivatingPanel, .utilityWindow]
        panel.title = "Counter"
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        if !panel.setFrameUsingName("FloatingCounter") { panel.center() }
        panel.setFrameAutosaveName("FloatingCounter")
        closing = NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: panel, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.set(false) }
        }
        return panel
    }
}
