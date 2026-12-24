import SwiftData
import SwiftUI

/// Records a shiny found during a hunt: the target (ends the hunt) or a phase (another shiny; the hunt goes on).
/// In an Area Hunt: which Pokémon is shiny, then keep hunting or complete the hunt.
struct FoundShinyView: View {
    let hunt: Hunt
    /// Area Hunt, chosen when the form opens: the Pokémon counted last.
    var preselected: Int?
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Single hunt: another shiny than the target.
    @State private var isPhase = false
    /// The Pokémon of the phase, or the one chosen in an Area Hunt.
    @State private var pokemonID: Int?
    @State private var complete = false
    @State private var picking: Int?
    @State private var isPicking = false
    @State private var nickname = ""
    @State private var notes = ""
    @State private var ballID: String?
    @State private var genderRaw: String?
    @State private var form: String?
    @State private var spots: SpindaSpots?
    @State private var details = CatchDetails()
    @State private var collector = CollectorDetails()
    @Query private var wishes: [Wish]
    @Query private var records: [CaughtRecord]
    /// The ball of a wish, filled in until another one is chosen.
    @State private var wished: String?
    /// The balls to tap; they stay in place while the form is open.
    @State private var balls: [Ball] = []
    @State private var naming = false
    @State private var typedName = ""
    @State private var sharing: CaughtRecord?
    @State private var shines = false

    private var changed: Bool {
        !nickname.isEmpty || !notes.isEmpty || ballID != wished || genderRaw != nil || form != nil || spots != nil || !details.isEmpty
            || !collector.isEmpty || (isPhase && pokemonID != nil)
    }

    /// The shiny; nil until it is chosen.
    private var shown: Int? { hunt.isArea || isPhase ? pokemonID : hunt.pokemonID }

    private var share: some View {
        Button("Share", systemImage: "square.and.arrow.up") { sharing = record() }.disabled(shown == nil)
    }

    var body: some View {
        let types = Pokedex.shared.entry(shown ?? hunt.pokemonID)?.types ?? ["normal"]
        let background = HuntBackground(types: types)
        let bright = background.isBright
        NavigationStack {
            VStack(spacing: 8) {
                // The sprite gets smaller first; only what still doesn't fit scrolls.
                ViewThatFits(in: .vertical) {
                    page(sprite: 230, bright)
                    page(sprite: 170, bright)
                    page(sprite: 110, bright)
                    ScrollView { page(sprite: 110, bright) }.scrollIndicators(.hidden)
                }
                .frame(maxHeight: .infinity)
                Button(action: save) { ShinyButton("Save", systemImage: "checkmark") }
                    .buttonStyle(OpenRowStyle())
                    .disabled(shown == nil).opacity(shown == nil ? 0.5 : 1)
            }
            .padding(.horizontal, 24).padding(.bottom, 8)
            .background { background.animation(.easeInOut, value: types) }
            .look(.dark)
            .tint(AppLook.shared.colored ? (bright ? .black : .white) : nil)
            .sheetBar(title: nil, dark: bright) { share }
            .pageTitle("Found a Shiny!")
            .navigationBarTitleDisplayMode(.inline)
            #if os(iOS)
            .toolbarColorScheme(AppLook.shared.colored ? (bright ? .light : .dark) : nil, for: .navigationBar)
            #endif
            #if os(iOS)
            .toolbar { ToolbarItem(placement: .primaryAction) { share } }
            #endif
            .sheetButton { CancelButton(changed: changed, isSymbol: true) { dismiss() } }
            .navigationDestination(isPresented: $isPicking) { PokemonPickerView(selection: $picking) }
        }
        .interactiveDismissDisabled(changed)
        .appSheet(item: $sharing) { ShareCardView(record: $0) }
        .alert("Nickname", isPresented: $naming) {
            TextField("Nickname", text: $typedName)
            Button("Done") { nickname = typedName.trimmingCharacters(in: .whitespaces) }
            Button("Cancel", role: .cancel) {}
        }
        .sensoryFeedback(.success, trigger: shown)
        .onAppear {
            if hunt.isArea, pokemonID == nil, let preselected { select(preselected) }
            withAnimation(reduceMotion ? nil : .bouncy(duration: 0.7).delay(0.15)) { shines = true }
        }
        .onChange(of: isPhase) { if isPhase && pokemonID == nil { isPicking = true } }
        .onChange(of: picking) { _, id in
            if let id { if hunt.isArea { select(id) } else { pokemonID = id } }
            picking = nil
        }
        .onChange(of: shown, initial: true) { old, id in
            if let id { fillBall(id) }
            if old != id { form = nil; spots = nil; genderRaw = nil }
            if balls.isEmpty { balls = Self.quickBalls(hunt.game, wished: wished, records: records) }
        }
    }

    // MARK: Page

    private func page(sprite size: CGFloat, _ bright: Bool) -> some View {
        VStack(spacing: 8) {
            if hunt.isArea { choices } else { FillSegments(options: [(false, hunt.pokemonName), (true, "Phase")], shown: $isPhase) }
            Spacer(minLength: 0)
            moment(size)
            Spacer(minLength: 0)
            if shown != nil {
                HStack(spacing: 6) {
                    HuntBlock(value: hunt.odds.label, title: "Odds")
                    HuntBlock(value: Format.percent(hunt.history.chanceNow), title: "by Now")
                    HuntBlock(value: Format.duration(max(hunt.elapsed() - hunt.lastShinyElapsed, 0)), title: "Time")
                }
                .padding(.bottom, 4)
                ballRow
                gender
                if hunt.isArea { FillSegments(options: [(false, keepName), (true, "Complete Hunt")], shown: $complete) }
                fields
            }
        }
        .look(bright ? .light : .dark)
        .padding(.top, 4)
    }

    /// The shiny with rays around it.
    @ViewBuilder private func moment(_ size: CGFloat) -> some View {
        if let id = shown {
            VStack(spacing: 0) {
                ZStack {
                    ForEach(0..<12, id: \.self) { i in
                        Capsule().fill(.yellow).stroke(.black.opacity(0.25), lineWidth: 0.5)
                            .frame(width: 5, height: (i.isMultiple(of: 2) ? 0.15 : 0.08) * size)
                            .offset(y: -(shines ? 0.63 : 0.3) * size)
                            .rotationEffect(.degrees(Double(i) * 30))
                    }
                    .opacity(shines ? 0.9 : 0)
                    .accessibilityHidden(true)
                    SpriteView(id: FormList.shared.slot(id, form: form, gender: genderRaw.flatMap(Gender.init(rawValue:))), spots: spots)
                        .frame(width: size, height: size * 0.92)
                        .scaleEffect(shines ? 1 : 0.6)
                }
                .frame(height: size * 1.42)
                Button { isPicking = true } label: {
                    HStack(spacing: 8) {
                        Text(nickname.isEmpty ? Pokedex.shared.name(id) : nickname)
                            .font(.system(size: 44, weight: .heavy, design: .rounded)).lineLimit(1).minimumScaleFactor(0.5)
                        if isPhase && !hunt.isArea { Image(systemName: "magnifyingglass").font(.title3.bold()).opacity(0.6) }
                    }
                }
                .buttonStyle(OpenRowStyle())
                .allowsHitTesting(isPhase && !hunt.isArea)
                if hunt.phaseEncounters > 0 {
                    Text("after \(Format.number(hunt.phaseEncounters))").font(.title3.bold().monospacedDigit()).opacity(0.75)
                }
            }
            .frame(maxWidth: .infinity)
        } else {
            VStack(spacing: 14) {
                Text(hunt.isArea ? "Which One?" : "Phase").font(.system(size: 44, weight: .heavy, design: .rounded))
                if !hunt.isArea {
                    Button { isPicking = true } label: { OpenChip { Label("Choose Pokémon", systemImage: "magnifyingglass") } }
                        .buttonStyle(OpenRowStyle())
                }
            }
        }
    }

    /// Area Hunt: its Pokémon, targets first, and any other.
    private var choices: some View {
        let slots = hunt.slots
        let ordered = (slots.filter(\.isTarget) + slots.filter { !$0.isTarget }).map(\.pokemonID)
        let ids = ordered + [pokemonID].compactMap { $0 }.filter { !ordered.contains($0) }
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 7), count: 6), spacing: 7) {
            ForEach(ids, id: \.self) { id in
                Button { withAnimation(.snappy) { select(id) } } label: {
                    SpriteView(id: id).padding(3).frame(maxWidth: .infinity).frame(height: 52).huntTile(isOn: id == pokemonID)
                }
                .buttonStyle(OpenRowStyle())
                .accessibilityLabel(Pokedex.shared.name(id))
                .accessibilityAddTraits(id == pokemonID ? .isSelected : [])
            }
            Button { isPicking = true } label: {
                Image(systemName: "magnifyingglass").font(.headline).foregroundStyle(Color.ink).frame(maxWidth: .infinity).frame(height: 52).huntTile(isOn: false)
            }
            .buttonStyle(OpenRowStyle())
            .accessibilityLabel("Another Pokémon")
        }
    }

    // MARK: Details

    /// Five balls: the wished one, those used last, then the usual ones of the game.
    static func quickBalls(_ game: Game, wished: String?, records: [CaughtRecord]) -> [Ball] {
        let here = CatchChance.balls(in: game).map(\.id)
        let known = here.isEmpty ? Ball.all.map(\.id) : here
        let last = records.filter { $0.game == game && $0.ballRaw != nil }.sorted { $0.date > $1.date }.compactMap(\.ballRaw)
        var out: [String] = []
        for id in [wished].compactMap({ $0 }) + last + ["poke", "great", "ultra", "luxury", "premier"].filter(known.contains) + known where !out.contains(id) { out.append(id) }
        return out.prefix(5).compactMap(Ball.named)
    }

    private var ballRow: some View {
        // One chosen from the whole list takes the last place.
        let chosen = Ball.named(ballID)
        let row = chosen.map { c in balls.contains(c) ? balls : balls.dropLast() + [c] } ?? balls
        return HStack(spacing: 7) {
            ForEach(row) { b in
                Button { withAnimation(.snappy) { ballID = ballID == b.id ? nil : b.id } } label: {
                    BallImage(ball: b).frame(width: 34, height: 34).frame(maxWidth: .infinity).frame(height: 48).huntTile(isOn: ballID == b.id)
                }
                .buttonStyle(OpenRowStyle())
                .accessibilityLabel(b.name)
                .accessibilityAddTraits(ballID == b.id ? .isSelected : [])
            }
            NavigationLink { BallGrid(ballID: $ballID, game: hunt.game, types: Pokedex.shared.entry(shown ?? hunt.pokemonID)?.types ?? ["normal"]) } label: {
                Image(systemName: "ellipsis").font(.headline).foregroundStyle(Color.ink).frame(maxWidth: .infinity).frame(height: 48).huntTile(isOn: false)
            }
            .buttonStyle(OpenRowStyle())
            .accessibilityLabel("All Balls")
        }
    }

    @ViewBuilder private var gender: some View {
        let options = shown.flatMap { Pokedex.shared.entry($0)?.genders } ?? []
        if options.count > 1 {
            FillSegments(options: options.map { (Optional($0.rawValue), "\($0.symbol) \($0.name)") } + [(nil, "None")], shown: $genderRaw)
        }
    }

    @ViewBuilder private var fields: some View {
        if let id = shown {
            if id == SpindaSpots.pokemonID {
                NavigationLink { SpotsEditor(spots: $spots, shiny: true, game: hunt.game) } label: { field("Spots", filled: spots != nil) }
                    .buttonStyle(OpenRowStyle())
            }
            if !FormList.shared.forms(of: id).isEmpty {
                NavigationLink { FormGrid(pokemonID: id, form: $form, shiny: true) } label: {
                    field(FormList.shared.form(form, of: id)?.name ?? "Form", filled: form != nil)
                }
                .buttonStyle(OpenRowStyle())
            }
            HStack(spacing: 8) {
                Button { typedName = nickname; naming = true } label: { field("Nickname", filled: !nickname.isEmpty) }
                NavigationLink { NotesPage(pokemonID: id, notes: $notes) } label: { field("Notes", filled: !notes.isEmpty) }
            }
            .buttonStyle(OpenRowStyle())
            HStack(spacing: 8) {
                NavigationLink { CatchDetailsView(details: $details, pokemonID: id, game: hunt.game, shiny: true) } label: { field("Battle Details", filled: !details.isEmpty) }
                NavigationLink {
                    CollectorView(details: $collector, scope: CollectorScope(game: hunt.game, location: .game(hunt.game)), profileID: hunt.profileID,
                                  pokemonID: id, shiny: true)
                } label: { field("Collector Details", filled: !collector.isEmpty) }
            }
            .buttonStyle(OpenRowStyle())
        }
    }

    private func field(_ title: String, filled: Bool) -> some View {
        HuntPill(height: 40) {
            HStack(spacing: 6) {
                if filled { Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.gold).accessibilityLabel("Filled in") }
                Text(title)
            }
            .font(.subheadline.weight(.semibold))
        }
    }

    // MARK: Saving

    private func isTarget(_ id: Int) -> Bool {
        hunt.isArea ? hunt.slots.first(where: { $0.pokemonID == id })?.isTarget ?? false : !isPhase
    }

    private var keepName: String { pokemonID.map(isTarget) == true || !hunt.hasTargets ? "Keep Hunting" : "Phase" }

    /// The last open target suggests completing; anything else suggests keeping on.
    private func select(_ id: Int) {
        pokemonID = id
        let open = hunt.slots.filter { $0.isTarget && !$0.found }
        complete = isTarget(id) && open.count <= 1 && open.contains(where: { $0.pokemonID == id })
    }

    private func fillBall(_ id: Int) {
        guard ballID == wished else { return }
        wished = Wish.ball(for: id, in: hunt.game, wishes: wishes, records: records)
        ballID = wished
    }

    private func fill(_ record: CaughtRecord) {
        record.ballRaw = ballID
        record.genderRaw = genderRaw
        record.form = form
        record.spots = spots
        record.details = details
        record.collector = collector
    }

    /// The catch as it would be saved now, for the share card. Not saved, and the hunt stays as it is.
    private func record() -> CaughtRecord? {
        guard let id = shown else { return nil }
        let record = hunt.shinyRecord(pokemonID: id, isTarget: isTarget(id), nickname: nickname, notes: "", now: hunt.elapsed())
        fill(record)
        return record
    }

    private func save() {
        guard let id = shown else { return }
        let undo = hunt.shinyUndo(for: id)
        if hunt.isArea && !hunt.slots.contains(where: { $0.pokemonID == id }) { hunt.addSlot(id) }
        let record = hunt.recordShiny(pokemonID: id, isTarget: isTarget(id), complete: hunt.isArea ? complete : !isPhase,
                                      nickname: nickname, notes: notes.trimmingCharacters(in: .whitespacesAndNewlines))
        fill(record)
        context.insert(record)
        try? context.save()
        CatchActions.offerUndo([record], in: context, also: undo)
        dismiss()
    }
}

private extension View {
    /// A tile on the colors, outlined in yellow while chosen.
    func huntTile(isOn: Bool) -> some View { modifier(HuntTile(isOn: isOn)) }
}

private struct HuntTile: ViewModifier {
    let isOn: Bool
    private var fill: Color { .dim(0.42) }
    func body(content: Content) -> some View {
        content.background(isOn ? AnyShapeStyle(Color.dim(0.75)) : AnyShapeStyle(fill), in: .rect(cornerRadius: 14))
            .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(.yellow, lineWidth: isOn ? 3 : 0) }
            .contentShape(.rect)
    }
}

private struct NotesPage: View {
    let pokemonID: Int
    @Binding var notes: String
    /// Typed here and handed on: straight into the form behind it, fast typing lost words.
    @State private var text: String
    @FocusState private var typing: Bool

    init(pokemonID: Int, notes: Binding<String>) {
        self.pokemonID = pokemonID
        _notes = notes
        _text = State(initialValue: notes.wrappedValue)
    }

    var body: some View {
        OpenPage(title: "Notes", types: Pokedex.shared.entry(pokemonID)?.types ?? ["normal"]) {
            HStack {
                OpenTitle("Notes").frame(maxWidth: .infinity, alignment: .leading)
                SpriteView(id: pokemonID).frame(width: 96, height: 96)
            }
            .padding(.bottom, 34)
        } content: {
            Color.clear.frame(height: 14)
            TextField("Notes", text: $text, prompt: Text("–"), axis: .vertical).textFieldStyle(.plain).labelsHidden().font(.title3)
                .focused($typing)
                .padding(16).frame(maxWidth: .infinity, minHeight: 220, alignment: .topLeading)
                .background(Color.box(0.1), in: .rect(cornerRadius: 18))
                .contentShape(.rect).onTapGesture { typing = true }
        } actions: { EmptyView() }
        .keyboardDismissable()
        .onAppear { typing = true }
        .onChange(of: text) { notes = text }
        .onDisappear { notes = text }
    }
}
