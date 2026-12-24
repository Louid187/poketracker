import AppKit
import SwiftData
import SwiftUI

/// The hunt the counters show: the chosen one while it can be counted, else the one being hunted.
enum CounterHunt {
    static func pick(_ hunts: [Hunt], chosen: String) -> Hunt? {
        let open = hunts.filter { $0.isActive && !$0.isOnHold }
        return open.first { $0.id.uuidString == chosen } ?? Hunt.current(in: open)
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

    private var hunt: Hunt? { CounterHunt.pick(hunts, chosen: chosen) }

    /// Like the hunt's own screen: its Pokémon's colors behind everything.
    var body: some View {
        let background = HuntBackground(types: hunt.flatMap { Pokedex.shared.entry($0.pokemonID)?.types } ?? ["psychic"])
        VStack(spacing: 8) {
            if let hunt {
                VStack(spacing: 4) {
                    header(hunt)
                    Text(Format.number(hunt.encounters))
                        .font(.system(size: 64, weight: .heavy, design: .rounded).monospacedDigit())
                        .contentTransition(.numericText(value: Double(hunt.encounters)))
                        .lineLimit(1)
                        .minimumScaleFactor(0.4)
                        .accessibilityLabel("\(Format.number(hunt.encounters)) Encounters")
                }
                .look(background.isBright ? .light : .dark)
                if hunt.isArea { slots(hunt) } else { plusMinus(hunt) }
                if !hunt.isArea { timer(hunt) }
            } else {
                ContentUnavailableView("No Hunts", systemImage: "scope").frame(height: 150)
            }
            if !floating {
                HStack(spacing: 8) {
                    Button { openMain() } label: { HuntPill(height: 32) { Text("Open PokeTracker").font(.subheadline.weight(.semibold)) } }
                    Button { FloatingCounter.shared.toggle() } label: {
                        HuntPill(height: 32) { Image(systemName: FloatingCounter.shared.isShown ? "pip.exit" : "pip.enter").font(.subheadline) }
                    }
                    .frame(width: 40).help("Floating Counter").accessibilityLabel("Floating Counter")
                    Button { NSApp.terminate(nil) } label: { HuntPill(height: 32) { Image(systemName: "power").font(.subheadline) } }
                        .frame(width: 40).help("Quit").accessibilityLabel("Quit")
                }
                .buttonStyle(OpenRowStyle())
                .padding(.top, 4)
            }
        }
        .padding(14)
        .frame(width: 260)
        .background { background }
        .look(.dark)
    }

    private func header(_ hunt: Hunt) -> some View {
        HStack(spacing: 10) {
            SpriteView(id: hunt.pokemonID).frame(width: 52, height: 52)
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
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 5) {
                        Text(hunt.title).font(.title3.bold()).lineLimit(1)
                        Image(systemName: "chevron.up.chevron.down").font(.caption2.bold()).opacity(0.6)
                    }
                    Text(hunt.odds.label).font(.subheadline.monospacedDigit()).opacity(0.75)
                }
                .contentShape(.rect)
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            Spacer(minLength: 0)
        }
    }

    private func plusMinus(_ hunt: Hunt) -> some View {
        HStack(spacing: 8) {
            Button { change { hunt.addEncounters(-hunt.increment) } } label: { HuntPill(height: 48) { Image(systemName: "minus") } }
                .frame(width: 56)
                .disabled(hunt.phaseEncounters == 0)
                .opacity(hunt.phaseEncounters == 0 ? 0.5 : 1)
                .accessibilityLabel("Minus \(hunt.increment)")
            Button { change { HuntCounting.add(to: hunt, in: context) } } label: {
                Text("+\(hunt.increment)").font(.system(size: 24, weight: .heavy, design: .rounded)).foregroundStyle(.black)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(Color.chosen, in: .capsule)
            }
        }
        .buttonStyle(OpenRowStyle())
    }

    private func slots(_ hunt: Hunt) -> some View {
        VStack(spacing: 8) {
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                    ForEach(hunt.slots.filter(\.isTarget) + hunt.slots.filter { !$0.isTarget }) { slot in
                        Button { change { HuntCounting.add(to: hunt, pokemonID: slot.pokemonID, in: context) } } label: {
                            VStack(spacing: 0) {
                                SpriteView(id: slot.pokemonID, shiny: slot.isTarget).frame(width: 46, height: 42)
                                Text(Format.number(slot.count)).font(.headline.monospacedDigit())
                            }
                            .foregroundStyle(Color.ink)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 4)
                            .background(Color.dim(0.42), in: .rect(cornerRadius: 12))
                            .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(slot.isTarget ? Color.yellow : .clear, lineWidth: 2) }
                        }
                        .buttonStyle(OpenRowStyle())
                        .accessibilityLabel("\(Pokedex.shared.name(slot.pokemonID)), \(slot.count)")
                    }
                }
            }
            .scrollIndicators(.hidden)
            .frame(height: hunt.slots.count > 3 ? 146 : 70)
            HStack(spacing: 8) {
                Button {
                    var taps = taps
                    guard let last = taps.takeBack(in: hunt) else { return }
                    tapsRaw = FilterStore.encode(taps)
                    change { hunt.tap(last.pokemonID, by: -last.count) }
                } label: { HuntPill(height: 40) { Image(systemName: "arrow.uturn.backward") } }
                    .buttonStyle(OpenRowStyle())
                    .frame(width: 56)
                    .disabled(taps.last(hunt) == nil)
                    .opacity(taps.last(hunt) == nil ? 0.5 : 1)
                    .accessibilityLabel("Undo")
                timer(hunt)
            }
        }
    }

    private var taps: AreaTaps { FilterStore.decode(tapsRaw, as: AreaTaps.self) ?? AreaTaps() }

    private func timer(_ hunt: Hunt) -> some View {
        Button {
            change { if hunt.isTimerRunning { hunt.pauseTimer() } else { hunt.startTimer() } }
        } label: {
            TimelineView(.periodic(from: .now, by: 1)) { tick in
                HuntPill(height: 40) {
                    HStack(spacing: 7) {
                        Image(systemName: hunt.isTimerRunning ? "pause.fill" : "play.fill")
                        Text(Format.duration(hunt.elapsed(at: tick.date))).monospacedDigit()
                    }
                }
            }
        }
        .buttonStyle(OpenRowStyle())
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
        // The hunt's colors go behind the title bar.
        panel.styleMask = [.titled, .closable, .nonactivatingPanel, .utilityWindow, .fullSizeContentView]
        panel.title = "Counter"
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isMovableByWindowBackground = true
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        // Its place by hand: the system restores the lower left corner while the window is still empty, so it moved down
        // by its height with every start.
        let saved = (UserDefaults.standard.string(forKey: "NSWindow Frame FloatingCounter") ?? "").split(separator: " ").compactMap { Double($0) }
        panel.setFrameAutosaveName("FloatingCounter")
        let screens = NSScreen.screens.map(\.visibleFrame)
        panel.center()
        if saved.count >= 4 {
            let frame = NSRect(x: saved[0], y: saved[1], width: saved[2], height: saved[3])
            if screens.contains(where: { $0.contains(frame) }) { panel.setFrameTopLeftPoint(NSPoint(x: frame.minX, y: frame.maxY)) }
        }
        closing = NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: panel, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.set(false) }
        }
        return panel
    }
}
