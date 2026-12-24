import SwiftUI

/// Recipes for a type, what they do to the odds, and the 30-minute timer. While one is running, its ring takes the
/// place of the types (user, 2026-12-24).
struct SandwichView: View {
    /// The target's types, listed first.
    let types: [String]
    /// The hunt it was opened from: its game, method and bonuses are used.
    var hunt: Hunt?
    /// Closes the sheet it is in.
    var done: (() -> Void)?
    @State private var type: String
    @State private var charm = false
    @State private var allRecipes = false
    @Environment(\.modelContext) private var context
    @AppStorage(SandwichBook.endKey) private var endsAt = 0.0
    @AppStorage(SandwichBook.typeKey) private var timerType = ""

    init(types: [String], hunt: Hunt? = nil, done: (() -> Void)? = nil) {
        self.types = types
        self.hunt = hunt
        self.done = done
        _type = State(initialValue: types.first ?? "normal")
    }

    var body: some View {
        let book = SandwichBook.shared
        let recipes = book.recipes[type] ?? []
        OpenPage(title: "Sandwich", types: [type]) {
            VStack(alignment: .leading, spacing: 8) {
                OpenTitle("Sandwich")
                WrapLayout(spacing: 6) {
                    typeMenu
                    if let hunt { OpenChip { hunt.game.nameText } }
                }
            }
            .padding(.bottom, 34)
        } content: {
            // Below the lowest point of the colors.
            Color.clear.frame(height: 14)
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                let left = endsAt - ctx.date.timeIntervalSince1970
                if left > 0 { ring(left, of: Double(book.minutes * 60)) } else { chooser }
            }
            if let first = recipes.first {
                DexHeading(title: Text(allRecipes ? "Recipes" : "Easiest Recipe"), count: allRecipes ? recipes.count : nil)
                card(first)
                if allRecipes { ForEach(recipes.dropFirst(), id: \.self) { card($0) } }
                if recipes.count > 1 {
                    Button(allRecipes ? "Show Less" : "Show All \(recipes.count)") { withAnimation { allRecipes.toggle() } }
                        .buttonStyle(.borderless).openRow()
                }
            }
            odds
            NavigationLink { HerbaView(game: hunt?.game) } label: {
                HStack { Text("Where to Get Herba Mystica").font(.headline); Spacer(); OpenArrow() }.openRow()
            }
            .buttonStyle(OpenRowStyle())
            .padding(.top, 8)
        } actions: {
            if let done { Button("Done", action: done) }
        }
        .onAppear {
            // Without a target, the page is about the sandwich that is running.
            if types.isEmpty, endsAt > Date().timeIntervalSince1970, book.recipes[timerType] != nil { type = timerType }
        }
    }

    /// The target's types first.
    private var order: [String] { types + PokemonType.all.filter { !types.contains($0) } }

    private var typeMenu: some View {
        Menu {
            Picker("Type", selection: $type) { ForEach(order, id: \.self) { Text(PokemonType.name($0)).tag($0) } }.pickerStyle(.inline)
        } label: {
            OpenChip {
                HStack(spacing: 5) {
                    Text(PokemonType.name(type))
                    Image(systemName: "chevron.up.chevron.down").font(.caption2.bold()).foregroundStyle(.secondary)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Type")
        .accessibilityValue(PokemonType.name(type))
    }

    private var chooser: some View {
        VStack(spacing: 12) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 6), spacing: 6) {
                ForEach(order, id: \.self) { t in
                    Button { type = t } label: {
                        Text(PokemonType.name(t)).font(.caption.bold()).lineLimit(1).minimumScaleFactor(0.65)
                            .padding(.horizontal, 3).frame(maxWidth: .infinity, minHeight: 34)
                            .foregroundStyle(PokemonType.isBright(t) ? .black : Color.ink)
                            .background(TypeShade.label(t, .dark), in: .capsule)
                            .overlay { if t == type { Capsule().strokeBorder(Color.mark, lineWidth: 3) } }
                    }
                    .buttonStyle(OpenRowStyle())
                    .accessibilityAddTraits(t == type ? .isSelected : [])
                }
            }
            powers
            OpenButton("Start \(SandwichBook.shared.minutes) Minutes", systemImage: "timer") {
                SandwichTimer.start(type: type, minutes: SandwichBook.shared.minutes, hunt: hunt, context: context)
                // Through this view's own storage too: a write from outside reaches it late.
                timerType = type
                endsAt = AppData.defaults.double(forKey: SandwichBook.endKey)
            }
        }
    }

    private var powers: some View {
        HStack(spacing: 8) { ForEach(["Sparkling", "Encounter", "Title"], id: \.self) { OpenBlock(value: "Lv. 3", title: "\($0) Power") } }
    }

    private func ring(_ left: Double, of full: Double) -> some View {
        VStack(spacing: 14) {
            HStack(spacing: 20) {
                ZStack {
                    Circle().stroke(Color.track(0.13), lineWidth: 13)
                    Circle().trim(from: 0, to: min(left / full, 1)).stroke(left < 120 ? .orange : .green, style: StrokeStyle(lineWidth: 13, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    VStack(spacing: 2) {
                        Text(Format.duration(left)).font(.title2.bold().monospacedDigit()).lineLimit(1).minimumScaleFactor(0.6)
                        Text(PokemonType.name(timerType)).font(.subheadline).foregroundStyle(.secondary)
                    }
                    .padding(18)
                }
                .frame(width: 144, height: 144)
                .accessibilityElement(children: .combine)
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(["Sparkling", "Encounter", "Title"], id: \.self) { p in
                        HStack { Text(p); Spacer(minLength: 4); Text("Lv. 3").foregroundStyle(.green) }.font(.headline)
                            .accessibilityElement(children: .combine)
                    }
                    Button {
                        SandwichTimer.stop(context)
                        endsAt = 0
                    } label: {
                        Text("Stop").font(.headline).foregroundStyle(Color.ink).frame(maxWidth: .infinity, minHeight: 38).background(.red.opacity(0.45), in: .capsule)
                    }
                    .buttonStyle(OpenRowStyle())
                }
            }
        }
        .padding(.horizontal, 7).padding(.vertical, 8)
    }

    private func card(_ r: SandwichBook.Recipe) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(r.fillings, id: \.self) { f in
                line("\(f.servings)×", f.name, (f.pieces == 1 ? "1 piece" : "\(f.pieces) pieces") + (f.servings > 1 ? " each" : ""))
            }
            ForEach(r.seasoningLines, id: \.self) { s in
                let parts = s.split(separator: " ", maxSplits: 1).map(String.init)
                line(parts.first ?? "", parts.count > 1 ? parts[1] : "", nil)
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.box(0.09), in: .rect(cornerRadius: 16))
        .padding(.vertical, 4)
    }

    private func line(_ count: String, _ name: String, _ pieces: String?) -> some View {
        HStack(spacing: 10) {
            Text(count).monospacedDigit().foregroundStyle(Color.gold).frame(width: 30, alignment: .leading)
            Text(name)
            Spacer(minLength: 0)
            if let pieces { Text(pieces).font(.subheadline).foregroundStyle(.secondary) }
        }
        .font(.headline)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var odds: some View {
        DexHeading(title: Text("Odds"))
        if let hunt {
            change(hunt.method.name(in: hunt.game), hunt.game, hunt.method, hunt.settings, chain: hunt.chain)
            Text("Sparkling Power in This Hunt").font(.headline).padding(.vertical, 6)
            SparklingLevels(level: Binding(get: { hunt.settings.sparklingPower }, set: { hunt.settings.sparklingPower = $0 }))
        } else {
            let s = HuntSettings(shinyCharm: charm)
            change(HuntMethod.randomEncounter.name(in: .scarlet), .scarlet, .randomEncounter, s, chain: 0)
            change(HuntMethod.massOutbreak.name(in: .scarlet) + " (60+)", .scarlet, .massOutbreak, s, chain: 60)
            OpenToggle("Shiny Charm", isOn: $charm).padding(.top, 4)
        }
    }

    private func change(_ title: String, _ game: Game, _ method: HuntMethod, _ settings: HuntSettings, chain: Int) -> some View {
        OddsChange(title: title, before: label(game, method, settings, 0, chain: chain), after: label(game, method, settings, 3, chain: chain))
    }

    private func label(_ game: Game, _ method: HuntMethod, _ settings: HuntSettings, _ power: Int, chain: Int) -> String {
        var s = settings
        s.sparklingPower = power
        return OddsCalculator.odds(game: game, method: method, settings: s, chain: chain).label
    }
}

/// "1/1366 → 1/683"
struct OddsChange: View {
    let title: String
    let before: String
    let after: String

    var body: some View {
        HStack(spacing: 8) {
            Text(title).font(.headline)
            Spacer(minLength: 4)
            Text(before).foregroundStyle(.secondary)
            Image(systemName: "arrow.right").font(.caption.bold()).foregroundStyle(.secondary).accessibilityLabel("to")
            Text(after).font(.title3.bold()).foregroundStyle(.green)
        }
        .monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
        .openRow()
        .accessibilityElement(children: .combine)
    }
}

/// Opens the helper from a Scarlet/Violet hunt and shows the time left.
struct SandwichPill: View {
    let hunt: Hunt
    @AppStorage(SandwichBook.endKey) private var endsAt = 0.0
    @AppStorage(SandwichBook.typeKey) private var timerType = ""
    @State private var showing = false
    @State private var ended = 0
    @Environment(\.modelContext) private var context

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            let left = endsAt - ctx.date.timeIntervalSince1970
            Button { showing = true } label: {
                OpenChip {
                    Label(left > 0 ? "\(PokemonType.name(timerType)) \(Format.duration(left))"
                                   : endsAt > 0 ? "Sandwich Over" : "Sandwich", systemImage: "fork.knife")
                        .monospacedDigit().foregroundStyle(left > 0 ? .green : endsAt > 0 ? .orange : Color.ink)
                }
            }
            .buttonStyle(OpenRowStyle())
        }
        .task(id: endsAt) {
            let left = endsAt - Date().timeIntervalSince1970
            guard left > 0 else { return }
            try? await Task.sleep(for: .seconds(left))
            if !Task.isCancelled {
                SandwichTimer.expire(context)
                ended += 1
            }
        }
        .sensoryFeedback(.warning, trigger: ended)
        .appSheet(isPresented: $showing, onDismiss: {
            let end = AppData.defaults.double(forKey: SandwichBook.endKey)
            endsAt = end < Date().timeIntervalSince1970 ? 0 : end
        }) {
            NavigationStack {
                SandwichView(types: hunt.pokemonTypes, hunt: hunt) { showing = false }
            }
        }
    }
}
