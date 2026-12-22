import SwiftData
import SwiftUI

/// The hunt screen: big counter, odds, chain and timer.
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
    @AppStorage(HuntTheme.storageKey) private var themeRaw = HuntTheme.standard.rawValue
    @AppStorage(AppTheme.storageKey) private var appThemeRaw = AppTheme.standard.rawValue
    @Environment(\.themeColor) private var appColor

    var body: some View {
        let odds = hunt.odds
        VStack(spacing: 16) {
            if hasConflict {
                Button("Sync Conflict", systemImage: "arrow.triangle.branch") { showingConflicts = true }
                    .buttonStyle(.bordered)
                    .tint(.orange)
            }
            if hunt.isArea {
                areaStatsRow(odds: odds)
                paceAndSandwich
                counter
                areaGrid
                if let label = hunt.chainLabel { chainRow(label: label) }
            } else {
                header
                statsRow(odds: odds)
                paceAndSandwich
                Spacer(minLength: 0)
                counter
                if let label = hunt.chainLabel { chainRow(label: label) }
                Spacer(minLength: 0)
            }
            if !hunt.isActive { completedBanner } else if hunt.isOnHold { onHoldBanner } else { controls }
        }
        .padding()
        .modifier(HuntThemeModifier(color: (HuntTheme(rawValue: themeRaw) ?? .standard)
            .screenColor(for: hunt, app: AppTheme(rawValue: appThemeRaw) ?? .standard, appColor: appColor)))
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
        .navigationTitle(hunt.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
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
        .sheet(isPresented: $showingFound) {
            if hunt.isArea { AreaFoundShinyView(hunt: hunt, preselected: taps.last(hunt)?.pokemonID) } else { FoundShinyView(hunt: hunt) }
        }
        .sheet(isPresented: $showingAddSlot) {
            NavigationStack { PokemonPickerView(selection: $addingSlot) }
        }
        .onChange(of: addingSlot) { _, id in
            if let id { hunt.addSlot(id) }
            addingSlot = nil
            showingAddSlot = false
        }
        .sheet(isPresented: $showingCurve) {
            OddsCurveView(history: hunt.history, hunt: hunt,
                          luck: Luck.average(allRecords.filter { $0.huntID == hunt.id }))
        }
        .sheet(isPresented: $showingPhases) {
            NavigationStack {
                PhaseTimelineView(huntID: hunt.id)
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { showingPhases = false } } }
            }
        }
        .sheet(isPresented: $showingConflicts) {
            NavigationStack {
                SyncConflicts()
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { showingConflicts = false } } }
            }
        }
        .sheet(isPresented: $showingEdit) { HuntEditView(hunt: hunt, onDelete: { dismiss() }) }
        .sensoryFeedback(.impact(weight: .light), trigger: tapCount)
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

    @ViewBuilder private var paceAndSandwich: some View {
        if hunt.isActive && !hunt.isOnHold {
            PaceRow(hunt: hunt)
            if SandwichBook.helps(game: hunt.game, method: hunt.method) { SandwichPill(hunt: hunt) }
            if EggData.helps(hunt) {
                EggPill(hunt: hunt) {
                    tapCount += 1
                    checkMilestones()
                }
            }
        }
    }

    private var hasConflict: Bool { conflicts.contains { $0.itemID == hunt.id } }

    private var header: some View {
        VStack(spacing: 4) {
            SpriteView(id: hunt.pokemonID)
                // Room for the Sync Conflict button.
                .frame(width: hasConflict ? 100 : 180, height: hasConflict ? 100 : 180)
            Text("\(hunt.game.nameText) · \(hunt.method.name(in: hunt.game))")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    private func statsRow(odds: Odds) -> some View {
        HStack {
            stat("Odds", odds.label)
            Divider().frame(height: 32)
            stat("Chance by now", Format.percent(hunt.history.chanceNow))
            Divider().frame(height: 32)
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                stat("Time", Format.duration(hunt.elapsed(at: ctx.date)))
            }
        }
        .padding(.vertical, 10)
        .background(.fill.tertiary, in: RoundedRectangle(cornerRadius: 14))
    }

    // MARK: Area Hunt

    private func areaStatsRow(odds: Odds) -> some View {
        HStack {
            stat("Odds", odds.label)
            Divider().frame(height: 32)
            if let target = hunt.targetOdds {
                stat("Target Odds", target.label)
                Divider().frame(height: 32)
                stat("Target by now", Format.percent(hunt.targetHistory?.chanceNow ?? 0))
            } else {
                stat("Chance by now", Format.percent(hunt.history.chanceNow))
            }
            Divider().frame(height: 32)
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                stat("Time", Format.duration(hunt.elapsed(at: ctx.date)))
            }
        }
        .padding(.vertical, 10)
        .background(.fill.tertiary, in: RoundedRectangle(cornerRadius: 14))
    }

    /// Area Hunt: what was tapped, for Undo.
    private var taps: AreaTaps { FilterStore.decode(tapsRaw, as: AreaTaps.self) ?? AreaTaps() }

    @discardableResult private func changeTaps<T>(_ change: (inout AreaTaps) -> T) -> T {
        var all = taps
        defer { tapsRaw = FilterStore.encode(all) }
        return change(&all)
    }

    private var areaGrid: some View {
        let slots = hunt.slots
        let shares = Hunt.shares(of: slots)
        let ordered = slots.filter(\.isTarget) + slots.filter { !$0.isTarget }
        return ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 10)], spacing: 10) {
                ForEach(ordered) { slot in
                    Button {
                        guard hunt.isActive else { return }
                        SandwichTimer.expire(context)
                        withAnimation(.snappy) { hunt.tap(slot.pokemonID, by: hunt.increment) }
                        changeTaps { $0.add(slot.pokemonID, count: hunt.increment, in: hunt) }
                        hunt.startTimer()
                        tapCount += 1
                        checkMilestones()
                    } label: {
                        AreaSlotCell(slot: slot, share: shares[slot.pokemonID] ?? 0)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(Pokedex.shared.name(slot.pokemonID)), \(slot.count)")
                }
                if hunt.isActive {
                    Button { showingAddSlot = true } label: {
                        Image(systemName: "plus")
                            .font(.title2)
                            .frame(maxWidth: .infinity, minHeight: 120)
                            .background(.fill.quaternary, in: RoundedRectangle(cornerRadius: 14))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Add Pokémon")
                }
            }
        }
    }

    private func stat(_ title: String, _ value: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.headline.monospacedDigit())
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private var counter: some View {
        VStack(spacing: 4) {
            Text(Format.number(hunt.encounters))
                .font(.system(size: 80, weight: .bold, design: .rounded).monospacedDigit())
                .contentTransition(.numericText(value: Double(hunt.encounters)))
                .minimumScaleFactor(0.4)
                .lineLimit(1)
            if hunt.phaseStartEncounters > 0 {
                Text("This phase: \(Format.number(hunt.phaseEncounters))")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func chainRow(label: String) -> some View {
        HStack {
            Text("\(label): \(Format.number(hunt.chain))")
                .font(.title3.monospacedDigit().weight(.semibold))
            if hunt.method.chainCanBreak && hunt.isActive {
                Button("Chain Broke", systemImage: "link.badge.plus") {
                    withAnimation { hunt.breakChain() }
                }
                .buttonStyle(.bordered)
                .tint(.red)
            }
        }
    }

    private var controls: some View {
        VStack(spacing: 12) {
            if hunt.isArea {
                Button {
                    guard let last = changeTaps({ $0.takeBack(in: hunt) }) else { return }
                    withAnimation { hunt.tap(last.pokemonID, by: -last.count) }
                } label: {
                    Label("Undo", systemImage: "arrow.uturn.backward").frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .disabled(taps.last(hunt) == nil)
            } else {
            HStack(spacing: 12) {
                Button {
                    withAnimation { hunt.addEncounters(-hunt.increment) }
                } label: {
                    Image(systemName: "minus")
                        .font(.title2.weight(.bold))
                        .frame(width: 64, height: 96)
                }
                .buttonStyle(.bordered)
                .disabled(hunt.phaseEncounters == 0)

                Button {
                    SandwichTimer.expire(context)
                    withAnimation(.snappy) { hunt.addEncounters(hunt.increment) }
                    hunt.startTimer()
                    tapCount += 1
                    checkMilestones()
                } label: {
                    Text("+\(hunt.increment)")
                        .font(.system(size: 44, weight: .heavy, design: .rounded))
                        .frame(maxWidth: .infinity, minHeight: 96)
                }
                .buttonStyle(.borderedProminent)
            }
            }
            HStack(spacing: 12) {
                Button {
                    if hunt.isTimerRunning { hunt.pauseTimer() } else { hunt.startTimer() }
                } label: {
                    Label(hunt.isTimerRunning ? "Pause" : "Start Timer",
                          systemImage: hunt.isTimerRunning ? "pause.fill" : "play.fill")
                        .foregroundStyle(Color.primary)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)

                Button { showingFound = true } label: {
                    Label("Found Shiny", systemImage: "sparkles")
                        .foregroundStyle(Color.primary)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(.yellow)
            }
            .controlSize(.large)
        }
    }

    private var onHoldBanner: some View {
        VStack(spacing: 12) {
            Label("On Hold", systemImage: "pause.circle.fill")
                .font(.title2.weight(.bold))
                .foregroundStyle(.secondary)
            Button {
                hunt.setOnHold(false)
                try? context.save()
            } label: {
                Label("Resume Hunt", systemImage: "play.fill").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
        .padding(.bottom)
    }

    private var completedBanner: some View {
        VStack(spacing: 8) {
            Label("Caught", systemImage: "sparkles")
                .font(.title2.weight(.bold))
                .foregroundStyle(Color.primary)
            if let date = hunt.completedAt {
                Text(Format.date(date)).foregroundStyle(.secondary)
            }
            Button("Resume Hunt") { confirmingResume = true }
                .buttonStyle(.bordered)
                .confirmationDialog("Resume this hunt? It moves back to Active.", isPresented: $confirmingResume,
                                    titleVisibility: .visible) {
                    Button("Resume Hunt") {
                        hunt.completedAt = nil
                        try? context.save()
                    }
                }
        }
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

/// One Pokémon in the Area Hunt grid: sprite, encounters, rate; targets outlined in gold.
struct AreaSlotCell: View {
    let slot: AreaSlot
    let share: Double

    var body: some View {
        VStack(spacing: 2) {
            SpriteView(id: slot.pokemonID, shiny: slot.isTarget).frame(width: 64, height: 64)
            Text(Format.number(slot.count))
                .font(.title3.monospacedDigit().weight(.bold))
                .contentTransition(.numericText(value: Double(slot.count)))
            Text(slot.rate != nil ? "\(Format.number(Int((share * 100).rounded())))%" : " ")
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 120)
        .background(.fill.tertiary, in: RoundedRectangle(cornerRadius: 14))
        .overlay {
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(slot.isTarget ? Color.yellow : .clear, lineWidth: 2)
        }
        .overlay(alignment: .topTrailing) {
            if slot.found {
                Image(systemName: "checkmark.seal.fill").foregroundStyle(.yellow).padding(6)
            }
        }
    }
}
