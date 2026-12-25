import SwiftData
import SwiftUI

// The Hunts screen (user, 2026-12-24): the current hunt big at the top, the others as cards in their colors. Both count
// without opening the hunt.

extension Hunt {
    /// The hunt being worked on: a running timer first, then the one counted last. Never one on hold or completed.
    static func current(in hunts: [Hunt]) -> Hunt? {
        let open = hunts.filter { $0.isActive && !$0.isOnHold }
        let running = open.filter(\.isTimerRunning)
        return (running.isEmpty ? open : running)
            .max { ($0.lastEncounterAt ?? $0.startedAt) < ($1.lastEncounterAt ?? $1.startedAt) }
    }

    /// Towards the open targets of an Area Hunt, else any shiny.
    var chanceNow: Double { (targetHistory ?? history).chanceNow }

    /// The Pokémon of an Area Hunt with a button on Hunts: targets still to find first, then those met most.
    static func buttonSlots(_ slots: [AreaSlot], limit: Int = 4) -> [Int] {
        let open = slots.filter { $0.isTarget && !$0.found }
        let rest = slots.filter { !$0.isTarget || $0.found }.enumerated()
            .sorted { ($1.element.count, $0.offset) < ($0.element.count, $1.offset) }.map(\.element)
        return (open + rest).prefix(limit).map(\.pokemonID)
    }
}

/// One button per Pokémon of an Area Hunt; a tap counts it.
struct AreaButtons: View {
    let hunt: Hunt
    let count: (Int) -> Void
    /// Set once, so no button moves while counting.
    @State private var order: [Int] = []

    var body: some View {
        let slots = hunt.slots
        let kept = order.filter { id in slots.contains { $0.pokemonID == id } }
        HStack(spacing: 7) {
            ForEach(kept.isEmpty ? Hunt.buttonSlots(slots) : kept, id: \.self) { id in
                if let slot = slots.first(where: { $0.pokemonID == id }) {
                    Button { count(id) } label: {
                        VStack(spacing: 0) {
                            SpriteView(id: id, shiny: slot.isTarget).frame(width: 56, height: 56)
                            Text(Format.number(slot.count)).font(.headline.monospacedDigit())
                                .contentTransition(.numericText(value: Double(slot.count)))
                                .lineLimit(1).minimumScaleFactor(0.6)
                        }
                        .padding(.vertical, 6).frame(maxWidth: .infinity)
                        .foregroundStyle(Color.ink)
                        .background(Color.dim(0.45), in: .rect(cornerRadius: 14))
                        .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(slot.isTarget ? Color.yellow : .clear, lineWidth: 2) }
                    }
                    .buttonStyle(OpenRowStyle())
                    .accessibilityLabel("\(Pokedex.shared.name(id)), \(slot.count)")
                }
            }
        }
        .onAppear { order = Hunt.buttonSlots(hunt.slots) }
    }
}

/// The hunt being worked on, at the top of Hunts.
struct CurrentHuntTop: View {
    let hunt: Hunt
    let count: (Int?) -> Void
    let toggleTimer: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            PaneLink(value: hunt) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Current Hunt").font(.headline).opacity(0.75)
                            OpenTitle(hunt.title)
                            WrapLayout(spacing: 6) {
                                OpenChip { hunt.game.nameText }
                                OpenChip { Text(hunt.method.name(in: hunt.game)) }
                                if let label = hunt.chainLabel { OpenChip { Text("\(label): \(Format.number(hunt.chain))").monospacedDigit() } }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        if !hunt.isArea { SpriteView(id: hunt.pokemonID).frame(width: 128, height: 128) }
                    }
                    HStack(alignment: .lastTextBaseline, spacing: 8) {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(Format.number(hunt.encounters))
                                .font(.system(size: 60, weight: .heavy, design: .rounded).monospacedDigit())
                                .contentTransition(.numericText(value: Double(hunt.encounters)))
                                .lineLimit(1).minimumScaleFactor(0.5)
                            if hunt.phaseStartEncounters > 0 {
                                Text("This phase: \(Format.number(hunt.phaseEncounters))").font(.subheadline.bold().monospacedDigit()).opacity(0.7)
                            }
                        }
                        Spacer(minLength: 0)
                        VStack(alignment: .trailing, spacing: 0) {
                            Text(Format.percent(hunt.chanceNow)).font(.title2.bold().monospacedDigit())
                            Text((hunt.targetOdds ?? hunt.odds).label).font(.subheadline.bold().monospacedDigit()).opacity(0.7)
                        }
                    }
                }
            }
            .buttonStyle(OpenRowStyle())
            if hunt.isArea {
                AreaButtons(hunt: hunt) { count($0) }
                timer
            } else {
                HStack(spacing: 8) {
                    Button { count(nil) } label: {
                        Text("+\(hunt.increment)").font(.title2.weight(.heavy)).foregroundStyle(AppLook.shared.colored ? .white : .black)
                            .frame(maxWidth: .infinity, minHeight: 54).background(AppLook.shared.colored ? Color.dim(0.75) : .chosen, in: .capsule)
                    }
                    .buttonStyle(OpenRowStyle())
                    timer.frame(width: 136)
                }
            }
        }
        // The colors end in points: the buttons stay above them.
        .padding(.bottom, 56)
    }

    private var timer: some View {
        Button(action: toggleTimer) {
            HStack(spacing: 7) {
                Image(systemName: hunt.isTimerRunning ? "pause.fill" : "play.fill")
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    Text(Format.duration(hunt.elapsed(at: ctx.date))).monospacedDigit()
                }
            }
            .font(.headline).lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(Color.ink)
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: hunt.isArea ? 44 : 54)
            .background(Color.dim(0.5), in: .capsule)
        }
        .buttonStyle(OpenRowStyle())
        .accessibilityLabel(hunt.isTimerRunning ? "Pause Timer" : "Start Timer")
    }
}

/// Another active hunt, on its Pokémon's colors.
struct HuntCard: View {
    let hunt: Hunt
    let count: (Int?) -> Void

    var body: some View {
        // Dark enough for white text.
        let colors = (Pokedex.shared.entry(hunt.pokemonID)?.types ?? ["normal"]).map { TypeShade.tile($0) }
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                PaneLink(value: hunt) { info }.buttonStyle(OpenRowStyle())
                if !hunt.isArea {
                    Button { count(nil) } label: {
                        Text("+\(hunt.increment)").font(.headline.weight(.heavy)).foregroundStyle(.black)
                            .lineLimit(1).minimumScaleFactor(0.6)
                            .frame(width: 50, height: 50).background(.yellow, in: .circle)
                            .padding(12).contentShape(.rect)
                    }
                    .buttonStyle(OpenRowStyle())
                }
            }
            if hunt.isArea { AreaButtons(hunt: hunt) { count($0) }.padding([.horizontal, .bottom], 12) }
        }
        .foregroundStyle(Color.ink)
        .background {
            ZStack {
                colors[0]
                CornerFill(colors.count > 1 ? colors[1] : .black.opacity(0.18))
            }
        }
        .clipShape(.rect(cornerRadius: 18))
        #if os(iOS)
        .contentShape(.contextMenuPreview, .rect(cornerRadius: 18))
        #endif
    }

    private var info: some View {
        HStack(spacing: 10) {
            if !hunt.isArea { SpriteView(id: hunt.pokemonID).frame(width: 74, height: 74) }
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    Text(hunt.title).font(.headline).lineLimit(1)
                    if hunt.isTimerRunning { Image(systemName: "timer").font(.caption.bold()).accessibilityLabel("Timer Running") }
                }
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(Format.number(hunt.encounters)).font(.title.bold().monospacedDigit())
                        .contentTransition(.numericText(value: Double(hunt.encounters)))
                    Text(Format.percent(hunt.chanceNow)).font(.subheadline.bold().monospacedDigit()).opacity(0.85)
                    Text((hunt.targetOdds ?? hunt.odds).label).font(.subheadline.monospacedDigit()).opacity(0.7)
                }
                .lineLimit(1).minimumScaleFactor(0.7)
                OpenBar(share: hunt.chanceNow, color: Color.ink, height: 5)
                Text("\(Text(hunt.game.name).bold()) · \(hunt.isArea ? "\(hunt.slots.count) Pokémon · " : "")\(hunt.method.name(in: hunt.game))")
                    .font(.caption).opacity(0.9).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.leading, 12).padding(.vertical, 12).padding(.trailing, hunt.isArea ? 12 : 0)
    }
}

/// Save file, running event and wishlist beside each other.
struct HuntTiles: View {
    let profile: GameProfile?
    let profiles: [GameProfile]
    let records: [CaughtRecord]
    /// Only their events are worth a tile.
    let games: Set<Game>
    let wishes: [Wish]
    let cards: [BingoCard]
    @AppStorage(HuntsTile.save) private var cardProfileRaw = ""
    @AppStorage(HuntsTile.event) private var showsEvent = true
    @AppStorage(HuntsTile.wishlist) private var showsWishlist = true
    @AppStorage("bingoCard") private var cardRaw = ""
    @AppStorage(RunningEvents.dismissedKey) private var dismissed = ""
    @AppStorage(EventReminder.key) private var reminders = false

    var body: some View {
        let events = RunningEvents.shared.open(games: games, got: RunningEvents.shared.got(records), dismissed: RunningEvents.ids(dismissed))
        HStack(spacing: 8) {
            if let profile { save(profile) }
            if showsEvent, let item = events.first { event(item, of: events) }
            if showsWishlist, !wishes.isEmpty || !cards.isEmpty { wishlist }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
        .task(id: "\(reminders) \(events.map(\.id))") { await EventReminder.update(events, on: reminders) }
    }

    private func save(_ p: GameProfile) -> some View {
        let progress = p.dex.map { ProfileProgress(dex: $0, records: records.filter { $0.profileID == p.id }, manual: p.registered) }
        return tile(value: p, title: p.nameText, text: progress.map { "\($0.done) / \($0.total)" } ?? "",
                    label: "\(p.displayName), \(progress.map { "\($0.done) of \($0.total), \($0.ownedCount) owned" } ?? "")") {
            if p.region != nil || p.ownCover != nil, let cover = p.cover { SpriteView(id: cover, shiny: false) } else { GameImage(game: p.game) }
        }
        .overlay(alignment: .topTrailing) {
            Menu { choice } label: { corner("chevron.up.chevron.down") }
                .menuIndicator(.hidden).buttonStyle(.plain).fixedSize().accessibilityLabel("Save File")
        }
    }

    @ViewBuilder private var choice: some View {
        Picker("Profile", selection: Binding(get: { profile?.id.uuidString ?? "" }, set: { cardProfileRaw = $0 })) {
            ForEach(profiles) { Text($0.displayName).tag($0.id.uuidString) }
        }
        .pickerStyle(.inline)
        Button("Hide", systemImage: "eye.slash") { cardProfileRaw = "hidden" }
    }

    /// The one that ends first; dismissing it shows the next.
    private func event(_ item: RunningEvents.Item, of all: [RunningEvents.Item]) -> some View {
        tile(value: item, title: Text(item.title), text: "Until \(item.endDay)",
             label: "Event, \(item.title), until \(item.endDay), \(item.gameList.map(\.name).joined(separator: ", "))") {
            RunningEventImage(item: item)
        }
        .overlay(alignment: .topTrailing) {
            Button { dismiss([item.id]) } label: { corner("xmark") }.buttonStyle(OpenRowStyle()).accessibilityLabel("Dismiss")
        }
        .overlay(alignment: .topLeading) {
            if all.count > 1 {
                Text("\(all.count)").font(.caption2.bold().monospacedDigit()).foregroundStyle(.secondary).padding(10)
                    .accessibilityLabel("\(all.count) Events")
            }
        }
        .contextMenu {
            Button("Dismiss", systemImage: "xmark") { dismiss([item.id]) }
            if all.count > 1 { Button("Dismiss All", systemImage: "xmark.circle") { dismiss(all.map(\.id)) } }
        }
    }

    private var wishlist: some View {
        let open = wishes.filter { $0.fulfilment(in: records) == nil }
        let top = open.min { ($0.priority.rank, $0.createdAt) < ($1.priority.rank, $1.createdAt) }
        let card = cards.first { $0.id.uuidString == cardRaw } ?? cards.last
        let lines = card.map { $0.progress.completedLines($0.filled(records)) }
        let text = "\(open.count) wanted" + (lines.map { " · Bingo \($0)" } ?? "")
        return tile(value: WishlistRoute.list, title: Text("Wishlist"), text: text,
                    label: "Wishlist, \(open.count) wanted" + (lines.map { ", Bingo: \($0) lines" } ?? "")) {
            if let top { SpriteView(id: top.pokemonID) } else { Image(systemName: "star.fill").font(.title2).foregroundStyle(Color.gold) }
        }
    }

    private func tile<V: Hashable>(value: V, title: Text, text: String, label: String, @ViewBuilder image: () -> some View) -> some View {
        PaneLink(value: value) {
            VStack(spacing: 2) {
                image().frame(width: 46, height: 46)
                title.font(.subheadline.bold())
                Text(text).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
            .lineLimit(1).minimumScaleFactor(0.65)
            .padding(.vertical, 10).padding(.horizontal, 6)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.box(0.09), in: .rect(cornerRadius: 16))
        }
        .buttonStyle(OpenRowStyle())
        .accessibilityLabel(label)
    }

    private func corner(_ symbol: String) -> some View {
        Image(systemName: symbol).font(.caption.bold()).foregroundStyle(.secondary).frame(width: 36, height: 36).contentShape(.rect)
    }

    private func dismiss(_ ids: [String]) {
        withAnimation { dismissed = RunningEvents.adding(ids, to: dismissed) }
    }
}
