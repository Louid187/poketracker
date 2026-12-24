import SwiftData
import SwiftUI

/// The yellow button of the hunt screens.
struct ShinyButton: View {
    let title: String
    let symbol: String
    init(_ title: String, systemImage: String) { self.title = title; symbol = systemImage }

    var body: some View {
        Label(title, systemImage: symbol).font(.title3.bold().monospacedDigit()).foregroundStyle(.black)
            .lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 54).background(.yellow, in: .capsule).contentShape(.capsule)
    }
}

/// Buttons that share the width on the colors, one is on.
struct FillSegments<ID: Hashable>: View {
    let options: [(id: ID, name: String)]
    @Binding var shown: ID
    private var fill: Color { .dim(0.42) }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.id) { o in
                Button { withAnimation(.snappy) { shown = o.id } } label: {
                    Text(o.name).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                        .padding(.horizontal, 6).frame(maxWidth: .infinity, minHeight: 36)
                        .foregroundStyle(o.id == shown ? .black : Color.ink)
                        .background(o.id == shown ? Color.chosen : .clear, in: .capsule)
                }
                .buttonStyle(OpenRowStyle())
                .accessibilityAddTraits(o.id == shown ? .isSelected : [])
            }
        }
        .padding(3).background(fill, in: .capsule)
    }
}

/// Up to three games to tap, those hunted in last, and a menu with all of them.
struct GameTiles: View {
    @Binding var game: Game
    @Query(sort: \Hunt.startedAt, order: .reverse) private var hunts: [Hunt]
    /// Stays while the form is open, so nothing moves when one is chosen.
    @State private var shown: [Game] = []

    /// The chosen game, its other versions and the last ones, without doubles.
    static func quick(_ game: Game, last: [Game]) -> [Game] {
        var out: [Game] = []
        for g in [game] + last + game.counterparts + [.scarlet, .violet] where !out.contains(g) { out.append(g) }
        return Array(out.prefix(3))
    }

    var body: some View {
        HStack(spacing: 8) {
            ForEach(shown) { g in
                Button { withAnimation(.snappy) { game = g } } label: {
                    // One line per word at most, so no name is hyphenated.
                    g.nameText.font(.headline).multilineTextAlignment(.center).lineLimit(g.name.contains(" ") ? 2 : 1).minimumScaleFactor(0.6)
                        .padding(.horizontal, 6).frame(maxWidth: .infinity, minHeight: 48)
                        .background(g == game ? Color.box(0.2) : .box(0.07), in: .rect(cornerRadius: 14))
                        .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(Color.mark, lineWidth: g == game ? 2 : 0) }
                }
                .buttonStyle(OpenRowStyle())
                .accessibilityAddTraits(g == game ? .isSelected : [])
            }
            Menu {
                Picker("Game", selection: $game) {
                    ForEach(Game.byGeneration, id: \.generation) { group in
                        Section("Generation \(group.generation)") { ForEach(group.games) { Text($0.name).tag($0) } }
                    }
                }
                .pickerStyle(.inline)
            } label: {
                Image(systemName: "ellipsis").font(.headline).foregroundStyle(Color.ink).frame(width: 48, height: 48)
                    .background(Color.box(0.07), in: .rect(cornerRadius: 14)).contentShape(.rect)
            }
            .buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
            .accessibilityLabel("All Games")
        }
        .onChange(of: game, initial: true) { _, g in
            if !shown.contains(g) { shown = Self.quick(g, last: shown.isEmpty ? hunts.map(\.game) : shown) }
        }
    }
}

/// Every method of the game with its odds and your bonuses, best first.
struct MethodList: View {
    let game: Game
    let settings: HuntSettings
    @Binding var method: HuntMethod

    struct Row: Identifiable {
        let method: HuntMethod
        /// The odds of the first encounter.
        let start: Odds
        /// With the longest chain, where that changes them.
        let best: Odds?
        var id: HuntMethod { method }
        var top: Double { max(best?.probability ?? 0, start.probability) }
    }

    static func rows(game: Game, settings: HuntSettings) -> [Row] {
        game.methods.map { m in
            let start = OddsCalculator.odds(game: game, method: m, settings: settings, chain: 0)
            let best = OddsCalculator.ahead(game: game, method: m, settings: settings, chain: 0).max { $0.odds < $1.odds }
            let odds = best.map { Odds(probability: $0.odds, isApproximate: $0.approximate ?? false) }
            return Row(method: m, start: start, best: odds.flatMap { $0.probability > start.probability ? $0 : nil })
        }
        .enumerated().sorted { $0.element.top == $1.element.top ? $0.offset < $1.offset : $0.element.top > $1.element.top }.map(\.element)
    }

    var body: some View {
        let rows = Self.rows(game: game, settings: settings)
        let most = rows.first?.top ?? 1
        VStack(spacing: 8) {
            ForEach(rows) { r in
                let on = r.method == method
                Button { withAnimation(.snappy) { method = r.method } } label: {
                    HStack(spacing: 12) {
                        Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.title3)
                            .foregroundStyle(on ? AnyShapeStyle(Color.gold) : AnyShapeStyle(.secondary)).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Text(r.method.name(in: game)).font(.headline)
                                Spacer(minLength: 0)
                                Text(r.start.label).font(.title3.bold().monospacedDigit())
                                if let best = r.best { Text("to \(best.label)").font(.subheadline.monospacedDigit()).foregroundStyle(.secondary) }
                            }
                            .lineLimit(1).minimumScaleFactor(0.7)
                            OpenBar(share: r.top / most, color: on ? Color.gold : .gray, height: 6)
                        }
                    }
                    .padding(.horizontal, 12).padding(.vertical, 9)
                    .background(on ? Color.box(0.14) : .box(0.05), in: .rect(cornerRadius: 14))
                }
                .buttonStyle(OpenRowStyle())
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}

/// The bonuses that apply to a game and method, as buttons.
struct OpenBonuses: View {
    let game: Game
    let method: HuntMethod
    @Binding var settings: HuntSettings

    var body: some View {
        let options = OddsCalculator.options(game: game, method: method)
        if !options.isEmpty || game.hasShinyCharm {
            DexHeading(title: Text("Bonuses"))
            VStack(alignment: .leading, spacing: 8) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 8)], spacing: 8) {
                    // Also where it doesn't change the odds: the catch still notes that you had it.
                    if game.hasShinyCharm { OpenToggle("Shiny Charm", isOn: $settings.shinyCharm) }
                    if options.contains(.lure) { OpenToggle("Lure", isOn: $settings.lure) }
                    if options.contains(.diglettBonus) { OpenToggle("Diglett Bonus", isOn: $settings.diglettBonus) }
                    if options.contains(.shinyParent) { OpenToggle("Shiny Parent", isOn: $settings.shinyParent) }
                }
                if options.contains(.sparklingPower) {
                    Text("Sparkling Power").font(.headline).padding(.top, 4)
                    OpenSegments(options: [(0, "None"), (1, "Lv. 1"), (2, "Lv. 2"), (3, "Lv. 3")], shown: $settings.sparklingPower)
                }
                if options.contains(.researchLevel) {
                    Text("Research Level").font(.headline).padding(.top, 4)
                    OpenSegments(options: ResearchLevel.allCases.map { ($0, $0.name) }, shown: $settings.researchLevel)
                }
            }
        }
    }
}

/// The save file of a hunt, only for games that have one.
struct OpenProfile: View {
    let game: Game
    @Binding var profileID: UUID?
    @Query private var profiles: [GameProfile]

    var body: some View {
        if profileID != nil || profiles.contains(where: { $0.game == game }) {
            OpenFact(title: "Save File") { ProfilePicker(game: game, profileID: $profileID).labelsHidden() }
        }
    }
}

extension View {
    /// A field to type in on an open page.
    func openField(width: CGFloat) -> some View {
        textFieldStyle(.plain).labelsHidden().multilineTextAlignment(.center).font(.headline.monospacedDigit())
            .foregroundStyle(Color.ink)
            .frame(width: width, height: 38).background(Color.box(0.13), in: .rect(cornerRadius: 10))
    }
}

/// A row with a number to type in.
struct OpenCount: View {
    let title: String
    @Binding var value: Int
    init(_ title: String, value: Binding<Int>) { self.title = title; _value = value }

    var body: some View {
        OpenFact(title: title) { CountField(title: title, value: $value).openField(width: 110) }
    }
}

struct OpenDuration: View {
    let title: String
    @Binding var seconds: Double

    var body: some View {
        OpenFact(title: title) {
            HStack(spacing: 6) {
                CountField(title: "Hours", value: DurationField.hours($seconds)).openField(width: 64)
                Text("h")
                CountField(title: "Minutes", value: DurationField.minutes($seconds)).openField(width: 52)
                Text("min")
            }
        }
    }
}

/// The Pokémon of an Area Hunt: targets (star), encounter rates in %, add and remove.
struct OpenSlots: View {
    @Binding var slots: [AreaSlot]
    /// When creating: each Pokémon's encounters and time so far (summed into the hunt).
    var showsProgress = false
    /// When editing: each Pokémon's encounters (changes move the hunt total).
    var showsCounts = false
    @State private var adding: Int?
    @Environment(\.entryTint) private var tint

    var body: some View {
        DexHeading(title: Text("Pokémon"), count: slots.isEmpty ? nil : slots.count)
        // Its own stack: rows of a lazy one must not share ids with others.
        VStack(alignment: .leading, spacing: 0) {
            ForEach($slots) { $slot in
                row($slot)
                if showsProgress || showsCounts { OpenCount("Encounters", value: $slot.count).padding(.leading, 38) }
                if showsProgress { OpenDuration(title: "Time", seconds: $slot.priorSeconds).padding(.leading, 38) }
            }
            NavigationLink { PokemonPickerView(selection: $adding) } label: {
                Label("Add Pokémon", systemImage: "plus").font(.headline).foregroundStyle(tint ?? .accentColor).openRow()
            }
            .buttonStyle(OpenRowStyle())
            if slots.contains(where: { $0.rate != nil }) {
                OpenFact("Total Rate", "\(Format.number(Int(slots.compactMap(\.rate).reduce(0, +).rounded())))%")
            }
            if showsProgress && slots.contains(where: { $0.count > 0 || $0.priorSeconds > 0 }) {
                OpenFact("Total Encounters", Format.number(slots.reduce(0) { $0 + $1.count }))
                OpenFact("Total Time", Format.duration(slots.reduce(0) { $0 + $1.priorSeconds }))
            }
        }
        .onChange(of: adding) { _, id in
            guard let id else { return }
            if !slots.contains(where: { $0.pokemonID == id }) { slots.append(AreaSlot(pokemonID: id)) }
            adding = nil
        }
    }

    private func row(_ slot: Binding<AreaSlot>) -> some View {
        let s = slot.wrappedValue
        return HStack(spacing: 10) {
            Button { slot.wrappedValue.isTarget.toggle() } label: {
                Image(systemName: s.isTarget ? "star.fill" : "star").font(.title3)
                    .foregroundStyle(s.isTarget ? AnyShapeStyle(Color.gold) : AnyShapeStyle(.secondary))
                    .frame(width: 28, height: 38)
            }
            .buttonStyle(OpenRowStyle())
            .accessibilityLabel(s.isTarget ? "Target" : "Not a target")
            SpriteView(id: s.pokemonID, shiny: s.isTarget).frame(width: 40, height: 40)
            Text(Pokedex.shared.name(s.pokemonID)).font(.headline).lineLimit(1).minimumScaleFactor(0.7)
            Spacer(minLength: 0)
            TextField("Rate", value: slot.rate, format: .number, prompt: Text("–")).keyboardType(.decimalPad).openField(width: 56)
            Text("%").foregroundStyle(.secondary)
            Button { withAnimation { slots.removeAll { $0.pokemonID == s.pokemonID } } } label: {
                Image(systemName: "xmark").font(.footnote.bold()).foregroundStyle(.secondary).frame(width: 26, height: 38)
            }
            .buttonStyle(OpenRowStyle())
            .accessibilityLabel("Remove")
        }
        .openRow(1)
    }
}

extension View {
    /// The main button of a page, fixed at the bottom. Out of the way while typing: the keyboard's Done would cover it.
    func bottomButton(@ViewBuilder _ button: () -> some View) -> some View {
        modifier(BottomButton(button: button().buttonStyle(OpenRowStyle())))
    }
}

private struct BottomButton<B: View>: ViewModifier {
    let button: B
    @State private var typing = false

    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .bottom) {
            if typing {
                Color.clear.frame(height: 56)
            } else {
                button.padding(.horizontal, 24).padding(.vertical, 8).background(Color.page)
            }
        }
        #if os(iOS)
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in typing = true }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in typing = false }
        #endif
    }
}
