import SwiftData
import SwiftUI

/// The hunt screen: a huge number on the Pokémon's colors, the odds and pace, and the buttons.
struct HuntCounterView: View {
    @Bindable var hunt: Hunt
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var showingFound = false
    @State private var showingEdit = false
    @State private var tapCount = 0
    @AppStorage(AreaTaps.key) private var tapsRaw = ""
    @State private var addingSlot: Int?
    @State private var showingAddSlot = false
    @State private var showingCurve = false
    @State private var showingPhases = false
    @Query private var allRecords: [CaughtRecord]
    @Query(filter: #Predicate<SyncMeta> { $0.pending != nil }) private var conflicts: [SyncMeta]
    @State private var showingConflicts = false
    @State private var confirmingResume = false
    @AppStorage(HuntMilestone.enabledKey) private var milestonesOn = true
    /// Milestones already announced in this phase.
    @State private var announced: Set<HuntMilestone> = []
    @State private var milestone: HuntMilestone?
    @State private var milestoneCount = 0

    /// How far the page is pulled down for the global search.
    @State private var pull = EntryScroll()

    var body: some View {
        screen
        .overlay(alignment: .top) {
            if let milestone { MilestoneBanner(milestone: milestone).id(milestoneCount) }
        }
        .onAppear { announced = hunt.milestones }
        .onChange(of: hunt.phaseStartEncounters) {
            announced = hunt.milestones
        }
        .onAppear { TrashUndo.shared.isOverHunt = true }
        .task(id: milestoneCount) {
            guard milestone != nil else { return }
            try? await Task.sleep(for: .seconds(3))
            if !Task.isCancelled { withAnimation { milestone = nil } }
        }
        .sensoryFeedback(.success, trigger: milestoneCount)
        .tabBarHidden()
        .toolbar {
            #if os(iOS)
            // The name is on the page itself.
            ToolbarItem(placement: .principal) { Color.clear.frame(width: 1, height: 1).accessibilityHidden(true) }
            #endif
            if hunt.isActive {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        hunt.setOnHold(!hunt.isOnHold)
                        try? context.save()
                    } label: {
                        Label(hunt.isOnHold ? "Resume" : "Put on Hold",
                              systemImage: hunt.isOnHold ? "play.circle" : "pause.circle")
                    }
                }
            }
            if allRecords.contains(where: { $0.huntID == hunt.id }) {
                ToolbarItem(placement: .primaryAction) {
                    Button { showingPhases = true } label: { Label("Phases", systemImage: "point.topleft.down.to.point.bottomright.curvepath") }
                }
            }
            ToolbarItem(placement: .primaryAction) {
                Button { showingCurve = true } label: { Label("Odds Curve", systemImage: "chart.line.uptrend.xyaxis") }
            }
            ToolbarItem(placement: .primaryAction) {
                Button { showingEdit = true } label: { Label("Edit", systemImage: "slider.horizontal.3") }
            }
        }
        // After the buttons, so Back stands left of them on the Mac.
        .pageTitle(hunt.title)
        .navigationBarTitleDisplayMode(.inline)
        #if os(macOS)
        .environment(\.pageBar, PageBar(showsTitle: false, dark: background.isBright))
        .modifier(ClearBar(clear: true))
        #endif
        .appSheet(isPresented: $showingFound) {
            if hunt.isArea { FoundShinyView(hunt: hunt, preselected: taps.last(hunt)?.pokemonID) } else { FoundShinyView(hunt: hunt) }
        }
        .appSheet(isPresented: $showingAddSlot) {
            NavigationStack { PokemonPickerView(selection: $addingSlot) }
        }
        .onChange(of: addingSlot) { _, id in
            if let id { hunt.addSlot(id) }
            addingSlot = nil
            showingAddSlot = false
        }
        .appSheet(isPresented: $showingCurve) {
            OddsCurveView(history: hunt.history, hunt: hunt,
                          luck: Luck.average(allRecords.filter { $0.huntID == hunt.id }))
        }
        .appSheet(isPresented: $showingPhases) {
            NavigationStack {
                PhaseTimelineView(huntID: hunt.id) { showingPhases = false }
            }
        }
        .appSheet(isPresented: $showingConflicts) {
            NavigationStack {
                SyncConflicts()
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { showingConflicts = false } } }
            }
        }
        .appSheet(isPresented: $showingEdit) { HuntEditView(hunt: hunt, onDelete: { dismiss() }) }
        .countFeedback(tapCount)
        .onDisappear {
            TrashUndo.shared.isOverHunt = false
            try? context.save()
            NotificationCenter.default.post(name: Achievements.checkNotification, object: nil)
        }
        .onChange(of: scenePhase) { _, phase in if phase != .active { try? context.save() } }
    }

    /// Announces the highest milestone just passed, once per phase.
    private func checkMilestones() {
        let new = hunt.milestones.subtracting(announced)
        guard let top = HuntMilestone.all.last(where: new.contains) else { return }
        announced.formUnion(new)
        guard milestonesOn else { return }
        withAnimation(.bouncy) { milestone = top }
        milestoneCount += 1
    }

    private var hasConflict: Bool { conflicts.contains { $0.itemID == hunt.id } }

    // MARK: Screen

    private var types: [String] { Pokedex.shared.entry(hunt.pokemonID)?.types ?? ["normal"] }

    private var background: HuntBackground {
        HuntBackground(types: types)
    }

    /// The Pokémon's colors over the whole screen; a tap anywhere above the buttons counts (user, 2026-12-24).
    private var screen: some View {
        let background = background
        let bright = background.isBright
        return VStack(spacing: 0) {
            Group {
                if hunt.isArea { areaPart } else { singlePart }
            }
            .look(bright ? .light : .dark)
            .modifier(SearchDrag(scroll: pull))
            bottom.padding(.top, 8)
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 8)
        .background { background }
        .look(.dark)
        .tint(AppLook.shared.colored ? (bright ? .black : .white) : nil)
        #if os(iOS)
        .toolbarColorScheme(AppLook.shared.colored ? (bright ? .light : .dark) : nil, for: .navigationBar)
        #endif
    }

    private var canCount: Bool { hunt.isActive && !hunt.isOnHold }

    private func count(_ pokemonID: Int? = nil) {
        guard canCount else { return }
        withAnimation(.snappy) { HuntCounting.add(to: hunt, pokemonID: pokemonID, in: context) }
        tapCount += 1
        checkMilestones()
    }

    private var singlePart: some View {
        VStack(spacing: 0) {
            top
            Spacer(minLength: 0)
            SpriteView(id: hunt.pokemonID).frame(maxWidth: 290, maxHeight: 230).layoutPriority(-1)
            number(130)
            HuntBlocks(hunt: hunt).padding(.top, 12)
            chain
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(.rect)
        .onTapGesture { count() }
        .pullsSearch(pull)
        .accessibilityAction(named: "+\(hunt.increment)") { count() }
    }

    private var areaPart: some View {
        VStack(spacing: 0) {
            top.contentShape(.rect).pullsSearch(pull)
            // Only the tiles scroll, and only when they don't fit.
            ViewThatFits(in: .vertical) {
                VStack(spacing: 0) { areaNumbers; areaGrid }
                VStack(spacing: 0) {
                    areaNumbers
                    ScrollView { areaGrid.padding(.vertical, 2) }.scrollIndicators(.hidden)
                }
            }
            .frame(maxHeight: .infinity)
        }
    }

    private var areaNumbers: some View {
        VStack(spacing: 0) {
            number(100)
            HuntBlocks(hunt: hunt).padding(.top, 8)
            chain
        }
        .contentShape(.rect)
        .pullsSearch(pull)
        .padding(.bottom, 14)
    }

    private var top: some View {
        VStack(alignment: .leading, spacing: 8) {
            OpenTitle(hunt.title)
            WrapLayout(spacing: 6) {
                OpenChip { hunt.game.nameText }
                OpenChip { Text(hunt.method.name(in: hunt.game)) }
                if hunt.isArea && hunt.hasTargets { OpenChip { Text(hunt.odds.label).monospacedDigit() } }
                if hunt.increment != 1 && !hunt.isArea { OpenChip { Text("+\(hunt.increment)") } }
                if canCount {
                    if SandwichBook.helps(game: hunt.game, method: hunt.method) { SandwichPill(hunt: hunt) }
                    if EggData.helps(hunt) {
                        EggPill(hunt: hunt) {
                            tapCount += 1
                            checkMilestones()
                        }
                    }
                }
                if hasConflict {
                    Button { showingConflicts = true } label: {
                        OpenChip { Label("Sync Conflict", systemImage: "arrow.triangle.branch").foregroundStyle(.orange) }
                    }
                    .buttonStyle(OpenRowStyle())
                }
            }
        }
        .padding(.top, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func number(_ size: CGFloat) -> some View {
        VStack(spacing: 2) {
            Text(Format.number(hunt.encounters))
                .font(.system(size: size, weight: .heavy, design: .rounded).monospacedDigit())
                .contentTransition(.numericText(value: Double(hunt.encounters)))
                .lineLimit(1).minimumScaleFactor(0.4)
                .accessibilityLabel("\(Format.number(hunt.encounters)) Encounters")
            if hunt.phaseStartEncounters > 0 {
                Text("This phase: \(Format.number(hunt.phaseEncounters))").font(.headline.monospacedDigit()).opacity(0.75)
            }
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private var chain: some View {
        if let label = hunt.chainLabel {
            HStack(spacing: 8) {
                HuntPill { Text("\(label): \(Format.number(hunt.chain))").monospacedDigit() }
                if hunt.method.chainCanBreak && hunt.isActive {
                    Button {
                        withAnimation { hunt.breakChain() }
                    } label: {
                        HuntPill { Label("Chain Broke", systemImage: "link.badge.plus") }
                    }
                    .buttonStyle(OpenRowStyle())
                }
            }
            .frame(maxWidth: 340)
            .padding(.top, 10)
        }
    }

    /// Area Hunt: what was tapped, for Undo.
    private var taps: AreaTaps { FilterStore.decode(tapsRaw, as: AreaTaps.self) ?? AreaTaps() }

    private var areaGrid: some View {
        let slots = hunt.slots
        let shares = Hunt.shares(of: slots)
        let ordered = slots.filter(\.isTarget) + slots.filter { !$0.isTarget }
        return LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 9)], spacing: 9) {
            ForEach(ordered) { slot in
                Button { count(slot.pokemonID) } label: { AreaSlotCell(slot: slot, share: shares[slot.pokemonID] ?? 0) }
                    .buttonStyle(OpenRowStyle())
                    .accessibilityLabel("\(Pokedex.shared.name(slot.pokemonID)), \(slot.count)")
            }
            if hunt.isActive {
                Button { showingAddSlot = true } label: { AddSlotCell() }
                    .buttonStyle(OpenRowStyle())
                    .accessibilityLabel("Add Pokémon")
            }
        }
    }

    // MARK: Buttons

    @ViewBuilder private var bottom: some View {
        if !hunt.isActive {
            VStack(spacing: 8) {
                Label(hunt.completedAt.map { "Caught · \(Format.date($0))" } ?? "Caught", systemImage: "sparkles")
                    .font(.headline).foregroundStyle(background.isBright ? .black : Color.ink)
                Button { confirmingResume = true } label: { HuntPill(height: 54) { Text("Resume Hunt") } }
                    .buttonStyle(OpenRowStyle())
                    .confirmationDialog("Resume this hunt? It moves back to Active.", isPresented: $confirmingResume,
                                        titleVisibility: .visible) {
                        Button("Resume Hunt") {
                            hunt.completedAt = nil
                            try? context.save()
                        }
                    }
            }
        } else if hunt.isOnHold {
            VStack(spacing: 8) {
                Label("On Hold", systemImage: "pause.circle.fill").font(.headline).foregroundStyle(background.isBright ? .black : Color.ink)
                Button {
                    hunt.setOnHold(false)
                    try? context.save()
                } label: { HuntPill(height: 54) { Label("Resume Hunt", systemImage: "play.fill") } }
                .buttonStyle(OpenRowStyle())
            }
        } else {
            HStack(spacing: 8) {
                takeBack
                Button {
                    if hunt.isTimerRunning { hunt.pauseTimer() } else { hunt.startTimer() }
                } label: {
                    HuntPill(height: 54) {
                        HStack(spacing: 7) {
                            Image(systemName: hunt.isTimerRunning ? "pause.fill" : "play.fill")
                            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                                Text(Format.duration(hunt.elapsed(at: ctx.date))).monospacedDigit()
                            }
                        }
                    }
                }
                .buttonStyle(OpenRowStyle())
                .accessibilityLabel(hunt.isTimerRunning ? "Pause Timer" : "Start Timer")
                Button { showingFound = true } label: {
                    Label(hunt.isArea ? "Found" : "Found Shiny", systemImage: "sparkles").font(.headline).foregroundStyle(.black)
                        .lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, 8)
                        .frame(maxWidth: .infinity, minHeight: 54).background(.yellow, in: .capsule)
                }
                .buttonStyle(OpenRowStyle())
                .accessibilityLabel("Found Shiny")
            }
        }
    }

    private var takeBack: some View {
        // `tapsRaw` changes with every tap, so the button follows it.
        let on = hunt.isArea ? taps.last(hunt) != nil : hunt.phaseEncounters > 0
        return Button { withAnimation { HuntCounting.takeBack(from: hunt) } } label: {
            if hunt.isArea {
                HuntPill(height: 54) { Label("Undo", systemImage: "arrow.uturn.backward") }
            } else {
                HuntPill(height: 54) { Image(systemName: "minus").font(.title3.bold()) }.frame(width: 64)
            }
        }
        .buttonStyle(OpenRowStyle())
        .disabled(!on)
        .opacity(on ? 1 : 0.5)
        .accessibilityLabel(hunt.isArea ? "Undo" : "−\(hunt.increment)")
    }
}

/// The notice for a passed milestone, shown over the hunt for three seconds.
struct MilestoneBanner: View {
    let milestone: HuntMilestone

    var body: some View {
        Label(milestone.title, systemImage: milestone.symbol)
            .font(.title3.bold().monospacedDigit())
            .foregroundStyle(.black)
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(LinearGradient(colors: MedalStyle.colors(tier: 3), startPoint: .top, endPoint: .bottom), in: Capsule())
            .shadow(color: .yellow.opacity(0.5), radius: 14)
            .padding(.top, 8)
            .transition(.move(edge: .top).combined(with: .opacity))
            .allowsHitTesting(false)
    }
}


/// A capsule with white text on the hunt screen.
struct HuntPill<Label: View>: View {
    var height: CGFloat = 44
    @ViewBuilder let label: Label
    private var fill: Color { .dim(0.42) }

    var body: some View {
        label.font(.headline).foregroundStyle(Color.ink).lineLimit(1).minimumScaleFactor(0.7)
            .padding(.horizontal, 10).frame(maxWidth: .infinity, minHeight: height)
            .background(fill, in: .capsule).contentShape(.capsule)
    }
}

/// Odds, chance by now, and with enough time on the timer the pace and the time left, beside each other.
struct HuntBlocks: View {
    let hunt: Hunt
    @Query private var days: [HuntDay]
    @AppStorage(HuntBox.key) private var boxesRaw = ""

    init(hunt: Hunt) {
        self.hunt = hunt
        let id = hunt.id
        _days = Query(filter: #Predicate<HuntDay> { $0.huntID == id })
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 10)) { ctx in
            let history = hunt.targetHistory ?? hunt.history
            let pace = hunt.isActive && !hunt.isOnHold ? HuntPace.of(hunt, days: days, now: ctx.date) : nil
            HuntBlockRows(blocks: shown.compactMap { box in
                func left(_ chance: Double) -> (String, String)? {
                    pace.map { ($0.secondsLeft(to: chance, history: history).map { Format.hours($0) } ?? "Reached", "to \(Int(chance * 100)) %") }
                }
                switch box {
                case .odds: return hunt.targetOdds.map { ($0.label, "Target") } ?? (hunt.odds.label, "Odds")
                case .now: return (Format.percent(history.chanceNow), "by Now")
                case .hour: return pace.map { (Format.number(Int($0.perHour.rounded())), "per Hour") }
                case .half: return left(0.5)
                case .most: return left(0.9)
                case .time: return (Format.duration(hunt.elapsed(at: ctx.date)), "Time")
                case .today:
                    let today = HuntDay.key(ctx.date)
                    return (Format.number(days.filter { $0.day == today }.reduce(0) { $0 + $1.encounters }), "Today")
                }
            })
        }
    }

    private var shown: [HuntBox] {
        let list = PartList<HuntBox>(raw: boxesRaw).shown
        // Running hunts show it on the timer button.
        guard !hunt.isActive || hunt.isOnHold, !list.contains(.time) else { return list }
        return Array(list.prefix(2)) + [.time] + list.dropFirst(2)
    }
}

/// Beside each other, in two rows when there are more than five.
struct HuntBlockRows: View {
    let blocks: [(value: String, title: String)]
    var body: some View {
        let half = blocks.count > 5 ? (blocks.count + 1) / 2 : blocks.count
        VStack(spacing: 6) {
            row(blocks.prefix(half))
            if half < blocks.count { row(blocks.dropFirst(half)) }
        }
    }
    private func row(_ list: ArraySlice<(value: String, title: String)>) -> some View {
        HStack(spacing: 6) { ForEach(Array(list), id: \.title) { HuntBlock(value: $0.value, title: $0.title) } }
    }
}

/// A number with what it is below, on the hunt screens.
struct HuntBlock: View {
    let value: String
    let title: String
    private var fill: Color { .dim(0.42) }

    var body: some View {
        VStack(spacing: 1) {
            Text(value).font(.headline.monospacedDigit())
            Text(title).font(.caption2).opacity(0.8)
        }
        .foregroundStyle(Color.ink).lineLimit(1).minimumScaleFactor(0.55)
        .padding(.vertical, 4).padding(.horizontal, 4).frame(maxWidth: .infinity, minHeight: 54)
        .background(fill, in: .rect(cornerRadius: 14))
        .accessibilityElement(children: .combine)
    }
}

/// One Pokémon in the Area Hunt grid: sprite, encounters, rate; targets outlined in yellow.
struct AreaSlotCell: View {
    let slot: AreaSlot
    let share: Double
    private var fill: Color { .dim(0.42) }

    var body: some View {
        VStack(spacing: 0) {
            SpriteView(id: slot.pokemonID, shiny: slot.isTarget).frame(width: 84, height: 74)
            Text(Format.number(slot.count))
                .font(.title2.bold().monospacedDigit())
                .contentTransition(.numericText(value: Double(slot.count)))
                .lineLimit(1).minimumScaleFactor(0.6)
            if slot.rate != nil {
                Text("\(Format.number(Int((share * 100).rounded()))) %").font(.caption.monospacedDigit()).opacity(0.8)
            }
        }
        .foregroundStyle(Color.ink)
        .padding(.vertical, 8).frame(maxWidth: .infinity, minHeight: 132)
        .background(fill, in: .rect(cornerRadius: 18))
        .overlay { RoundedRectangle(cornerRadius: 18).strokeBorder(slot.isTarget ? Color.yellow : .clear, lineWidth: 2.5) }
        .overlay(alignment: .topTrailing) {
            if slot.found { Image(systemName: "checkmark.seal.fill").foregroundStyle(Color.gold).padding(8) }
        }
    }
}

private struct AddSlotCell: View {
    private var fill: Color { .dim(0.42) }
    var body: some View {
        Image(systemName: "plus").font(.title2.bold()).foregroundStyle(Color.ink)
            .frame(maxWidth: .infinity, minHeight: 132)
            .background(fill.opacity(0.5), in: .rect(cornerRadius: 18))
    }
}
