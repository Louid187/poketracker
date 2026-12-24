import SwiftData
import SwiftUI

/// What an AI needs to write a plan: the game, the games it may use, and the missing Pokémon.
struct PlanRequestView: View {
    @Environment(\.dismiss) private var dismiss
    @Query private var allRecords: [CaughtRecord]
    @AppStorage("lastGame") private var lastGameRaw = Game.scarlet.rawValue
    @State private var game: Game = .scarlet
    @State private var generations: Set<Int> = []
    @State private var includeForms = false
    @State private var allowed: Set<Game> = []
    @State private var copied = false
    /// Coming back from the page with all games must not start over.
    @State private var isReady = false

    private var caught: Set<Int> { Set(allRecords.filter { !$0.isShiny }.map(\.currentPokemonID)) }

    var body: some View {
        let caught = caught
        let request = PlanRequest.make(game: game, generations: generations, includeForms: includeForms, caught: caught,
                                       allowed: Game.allCases.filter { allowed.contains($0) && $0 != game })
        let missing = PlanRequest.missing(includeForms: includeForms, caught: caught)
        NavigationStack {
            OpenPage(title: "Plan Request", types: game.mascot.flatMap(Pokedex.shared.entry)?.types ?? ["normal"]) {
                top(missing: request.missing.count, owned: request.owned.count)
            } content: {
                Color.clear.frame(height: 14)
                DexHeading(title: Text("Game"))
                GameTiles(game: $game)
                DexHeading(title: Text("Also Allowed"))
                AllowedGameTiles(main: game, allowed: $allowed)
                DexHeading(title: Text("Generations"))
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                    ForEach(1...9, id: \.self) { generation($0, missing: missing[$0] ?? 0) }
                }
                Toggle(isOn: $includeForms) { Text("Include Forms").font(.headline) }.rowSwitch()
                    .openRow().padding(.top, 10)
            } actions: { EmptyView() }
            .bottomButton {
                HStack(spacing: 8) {
                    Button {
                        if let data = try? request.data() { Platform.copy(String(decoding: data, as: UTF8.self)) }
                        copied = true
                    } label: {
                        Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc").font(.headline)
                            .foregroundStyle(Color.ink).frame(width: 124, height: 54).background(Color.box(0.16), in: .capsule)
                    }
                    if let url = file(request) {
                        ShareLink(item: url) { ShinyButton("Share Request", systemImage: "square.and.arrow.up") }
                    }
                }
                .disabled(generations.isEmpty)
                .opacity(generations.isEmpty ? 0.4 : 1)
            }
            .sheetButton { CancelButton(changed: false, isSymbol: true) { dismiss() } }
            .onAppear {
                guard !isReady else { return }
                isReady = true
                game = Game(rawValue: lastGameRaw) ?? .scarlet
                generations = Set(1...game.generation)
                allowed = Set(game.counterparts)
            }
            .onChange(of: game) { _, g in
                allowed = Set(g.counterparts)
                generations = Set(1...g.generation)
                copied = false
            }
            .onChange(of: allowed) { copied = false }
            .onChange(of: generations) { copied = false }
            .onChange(of: includeForms) { copied = false }
        }
    }

    private func top(missing: Int, owned: Int) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Plan Request").font(.headline).opacity(0.75)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(missing)").font(.system(size: 60, weight: .heavy, design: .rounded)).contentTransition(.numericText())
                    Text("missing").font(.title2.bold())
                }
                .lineLimit(1).minimumScaleFactor(0.5)
                .accessibilityElement(children: .combine)
                OpenChip { Text("\(owned) owned") }
            }
            Spacer(minLength: 0)
            GameImage(game: game).frame(width: 118, height: 104)
        }
        .padding(.bottom, 34)
        .animation(.snappy, value: missing)
    }

    private func generation(_ g: Int, missing: Int) -> some View {
        let on = generations.contains(g)
        return Button { if on { generations.remove(g) } else { generations.insert(g) } } label: {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(g)").font(.title.weight(.heavy))
                Text(on ? "\(missing) missing" : "\(missing)").font(.caption.weight(.semibold)).opacity(0.7)
            }
            .lineLimit(1).minimumScaleFactor(0.6).padding(.horizontal, 6)
            .foregroundStyle(on ? .black : Color.ink)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(on ? Color.chosen : .box(0.09), in: .rect(cornerRadius: 14))
        }
        .buttonStyle(OpenRowStyle())
        .accessibilityLabel("Generation \(g), \(missing) missing")
        .accessibilityAddTraits(on ? [.isToggle, .isSelected] : .isToggle)
    }

    private func file(_ request: PlanRequest) -> URL? {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("Plan Request - \(game.name) \(request.scope).json")
        do {
            try request.data().write(to: url)
            return url
        } catch { return nil }
    }
}

/// The games a plan may use too: those that are on, a few more to tap, and a page with all of them.
struct AllowedGameTiles: View {
    let main: Game
    @Binding var allowed: Set<Game>
    /// Keeps its order while the form is open, so nothing moves with a tap.
    @State private var shown: [Game] = []
    @Query(sort: \Hunt.startedAt, order: .reverse) private var hunts: [Hunt]

    /// The allowed games first, then others up to a full row of three.
    static func shown(_ allowed: Set<Game>, main: Game, last: [Game]) -> [Game] {
        var out = Game.allCases.filter { allowed.contains($0) && $0 != main }
        let same = Game.allCases.filter { $0.generation == main.generation }
        for g in main.counterparts + same + last + [.scarlet, .violet, .sword] where out.count % 3 != 0 || out.isEmpty {
            if g != main, !out.contains(g) { out.append(g) }
        }
        return out
    }

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(spacing: 8) {
                ForEach(Array(stride(from: 0, to: shown.count, by: 3)), id: \.self) { i in
                    HStack(spacing: 8) { ForEach(shown[i..<min(i + 3, shown.count)]) { tile($0) } }
                }
            }
            NavigationLink { AllowedGamesView(main: main, allowed: $allowed) } label: {
                Image(systemName: "ellipsis").font(.headline).foregroundStyle(Color.ink).frame(width: 48, height: 48)
                    .background(Color.box(0.07), in: .rect(cornerRadius: 14)).contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("All Games")
        }
        .onChange(of: main, initial: true) { shown = Self.shown(allowed.subtracting([main]), main: main, last: hunts.map(\.game)) }
        .onChange(of: allowed) { _, new in
            if !new.subtracting([main]).isSubset(of: shown) { shown = Self.shown(new, main: main, last: hunts.map(\.game)) }
        }
    }

    private func tile(_ g: Game) -> some View {
        let on = allowed.contains(g)
        return Button { withAnimation(.snappy) { if on { allowed.remove(g) } else { allowed.insert(g) } } } label: {
            g.nameText.font(.headline).multilineTextAlignment(.center).lineLimit(g.name.contains(" ") ? 2 : 1).minimumScaleFactor(0.6)
                .padding(.horizontal, 6).frame(maxWidth: .infinity, minHeight: 48)
                .background(on ? Color.box(0.2) : .box(0.07), in: .rect(cornerRadius: 14))
                .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(Color.mark, lineWidth: on ? 2 : 0) }
        }
        .buttonStyle(OpenRowStyle())
        .accessibilityAddTraits(on ? [.isToggle, .isSelected] : .isToggle)
    }
}

/// Other games a plan may use, grouped by generation.
struct AllowedGamesView: View {
    let main: Game
    @Binding var allowed: Set<Game>

    var body: some View {
        let count = allowed.subtracting([main]).count
        OpenPage(title: "Also Allowed", types: main.mascot.flatMap(Pokedex.shared.entry)?.types ?? ["normal"]) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 8) {
                    OpenTitle("Also Allowed")
                    OpenChip { Text(count == 1 ? "1 game" : "\(count) games") }
                }
                Spacer(minLength: 0)
                GameImage(game: main).frame(width: 118, height: 104)
            }
            .padding(.bottom, 34)
        } content: {
            Color.clear.frame(height: 14)
            ForEach(Game.byGeneration, id: \.generation) { group in
                DexHeading(title: Text("Generation \(group.generation)"))
                VStack(spacing: 6) {
                    ForEach(group.games.filter { $0 != main }) { g in
                        let on = allowed.contains(g)
                        Button { if on { allowed.remove(g) } else { allowed.insert(g) } } label: {
                            HStack(spacing: 12) {
                                Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.title3)
                                    .foregroundStyle(on ? AnyShapeStyle(Color.gold) : AnyShapeStyle(.secondary)).accessibilityHidden(true)
                                g.nameText.font(.headline)
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 12).frame(minHeight: 46)
                            .background(on ? Color.box(0.14) : .box(0.05), in: .rect(cornerRadius: 14))
                        }
                        .buttonStyle(OpenRowStyle())
                        .accessibilityAddTraits(on ? [.isToggle, .isSelected] : .isToggle)
                    }
                }
            }
        } actions: { EmptyView() }
    }
}

/// Paste a plan copied from a chat: the system Paste button (no permission prompt) or the text box.
struct PlanPasteView: View {
    var onImport: (PlanFile) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var error: String?

    var body: some View {
        NavigationStack {
            OpenPage(title: "Paste Plan", types: ["normal"]) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Route Plan").font(.headline).opacity(0.75)
                    OpenTitle("Paste Plan")
                    PasteButton(payloadType: String.self) { strings in
                        text = strings.joined(separator: "\n")
                        load()
                    }
                    .buttonBorderShape(.capsule).tint(.black)
                }
                .padding(.bottom, 34)
            } content: {
                Color.clear.frame(height: 14)
                if let error {
                    Label(error, systemImage: "exclamationmark.triangle.fill").font(.headline).foregroundStyle(.orange).padding(.bottom, 6)
                }
                DexHeading(title: Text("Plan JSON"))
                TextEditor(text: $text)
                    .font(.caption.monospaced())
                    .scrollContentBackground(.hidden)
                    .padding(10).frame(height: 280)
                    .background(Color.box(0.09), in: .rect(cornerRadius: 14))
                    .accessibilityLabel("Plan JSON")
            } actions: { EmptyView() }
            .bottomButton {
                Button(action: load) { ShinyButton("Import", systemImage: "square.and.arrow.down") }
                    .disabled(text.isEmpty).opacity(text.isEmpty ? 0.4 : 1)
            }
            .keyboardDismissable()
            .sheetButton { CancelButton(changed: false, isSymbol: true) { dismiss() } }
        }
    }

    private func load() {
        do {
            let file = try PlanImport.load(Data(text.utf8))
            dismiss()
            onImport(file)
        } catch {
            self.error = error.localizedDescription
        }
    }
}
