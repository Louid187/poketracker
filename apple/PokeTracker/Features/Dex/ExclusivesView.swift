import SwiftUI
import SwiftData

/// What only one of two versions has, side by side (user, 2026-12-24: idea 1, "Face to Face", with Missing / All from idea 3).
struct ExclusivesView: View {
    @Query private var records: [CaughtRecord]
    @AppStorage("lastGame") private var lastGameRaw = Game.scarlet.rawValue
    @State private var chosen: VersionPair?
    /// Only this version, after a tap on it.
    @State private var only: Game?
    @State private var show = Show.missing

    private enum Show { case missing, all }

    var body: some View {
        if let pair = chosen ?? VersionPair.start(Game(rawValue: lastGameRaw)) { page(pair) }
    }

    private func page(_ pair: VersionPair) -> some View {
        let owned = Set(records.map(\.currentPokemonID))
        let lists = pair.games.map { Availability.shared.exclusives(of: $0) }
        func open(_ line: [Int]) -> Bool { show == .all || !line.allSatisfy(owned.contains) }
        // A row stays until both sides are complete, so counterparts keep facing each other.
        let sideBySide = VersionPair.rows(VersionPair.lines(of: pair.left), VersionPair.lines(of: pair.right))
            .filter { $0.sides.compactMap { $0 }.contains(where: open) }
        return OpenPage(title: "Version Exclusives", types: types(pair)) {
            VStack(spacing: 8) {
                menu(pair)
                HStack(alignment: .bottom, spacing: 0) {
                    ForEach(pair.games.indices, id: \.self) { i in
                        side(pair.games[i], missing: lists[i].filter { !owned.contains($0) }.count, mirrored: i == 1)
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.bottom, 44)
        } content: {
            Color.clear.frame(height: 12)
            OpenSegments(options: [(id: Show.missing, name: "Missing"), (id: .all, name: "All")], shown: $show)
                .padding(.bottom, 12)
            if let only {
                let lines = VersionPair.lines(of: only).filter(open)
                rows(stride(from: 0, to: lines.count, by: 2).map { [lines[$0], $0 + 1 < lines.count ? lines[$0 + 1] : nil] }, pair: pair, owned: owned)
                if lines.isEmpty { done }
            } else {
                rows(sideBySide.map(\.sides), pair: pair, owned: owned)
                if sideBySide.isEmpty { done }
            }
        } actions: { EmptyView() }
        .sensoryFeedback(.selection, trigger: only)
    }

    /// The colors of both box-art Pokémon, two different ones.
    private func types(_ pair: VersionPair) -> [String] {
        let both = pair.games.map { $0.mascot.flatMap(Pokedex.shared.entry)?.types ?? ["normal"] }
        return [both[0][0], both[1].first { $0 != both[0][0] } ?? both[1][0]]
    }

    private func menu(_ pair: VersionPair) -> some View {
        Menu {
            Picker("Versions", selection: Binding(get: { pair }, set: { chosen = $0; only = nil })) {
                ForEach(VersionPair.all.reversed()) { Text($0.name).tag($0) }
            }
            .pickerStyle(.inline)
        } label: {
            OpenChip {
                HStack(spacing: 5) {
                    Text("\(pair.left.nameText) · \(pair.right.nameText)")
                    Image(systemName: "chevron.up.chevron.down").font(.caption2.bold()).foregroundStyle(.secondary)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Versions")
        .accessibilityValue(pair.name)
    }

    private func side(_ game: Game, missing: Int, mirrored: Bool) -> some View {
        Button { withAnimation(.snappy) { only = only == game ? nil : game } } label: {
            VStack(spacing: -2) {
                if let id = game.mascot { SpriteView(id: id, shiny: false).frame(width: 118, height: 118).scaleEffect(x: mirrored ? -1 : 1) }
                Text(game.name).font(.title3.weight(.black)).lineLimit(1).minimumScaleFactor(0.6)
                Text("\(missing)").font(.system(size: 50, weight: .black)).monospacedDigit()
                Text("Missing").font(.subheadline.bold()).opacity(0.8)
            }
            .frame(maxWidth: .infinity)
            .contentShape(.rect)
            .opacity(only == nil || only == game ? 1 : 0.4)
        }
        .buttonStyle(OpenRowStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(game.name), \(missing) missing")
        .accessibilityAddTraits(only == game ? [.isButton, .isSelected] : .isButton)
    }

    // Lines are rows of the page, so only those on screen load.
    private func rows(_ rows: [[[Int]?]], pair: VersionPair, owned: Set<Int>) -> some View {
        ForEach(rows, id: \.self) { row in
            HStack(spacing: 10) {
                ForEach(row.indices, id: \.self) { i in
                    if let line = row[i] {
                        ExclusiveTile(line: line, owned: owned, third: pair.third)
                    } else {
                        Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.bottom, 8)
        }
    }

    private var done: some View {
        Label("All Caught", systemImage: "checkmark.circle.fill").font(.headline).foregroundStyle(.green)
            .frame(maxWidth: .infinity, minHeight: 60)
    }
}

/// An evolution line; each of its Pokémon opens its page.
private struct ExclusiveTile: View {
    let line: [Int]
    let owned: Set<Int>
    let third: Game?

    var body: some View {
        let last = Pokedex.shared.entry(line[line.count - 1])
        VStack(spacing: 2) {
            HStack(spacing: 0) {
                ForEach(line, id: \.self) { id in
                    if let entry = Pokedex.shared.entry(id) {
                        PaneLink(value: entry) {
                            SpriteView(id: id, shiny: false).frame(maxWidth: 62).frame(height: 62)
                                .overlay(alignment: .topTrailing) { if owned.contains(id) { check } }
                                .frame(maxWidth: .infinity)
                                .contentShape(.rect)
                        }
                        .buttonStyle(OpenRowStyle())
                        .accessibilityLabel("\(entry.displayName), \(owned.contains(id) ? "caught" : "missing")")
                    }
                }
            }
            // Text that shrinks to fit keeps the height of its font, so all tiles are equally tall.
            Text(" ").font(.subheadline.bold()).frame(maxWidth: .infinity)
                .overlay { Text(last?.displayName ?? "").font(.subheadline.bold()).lineLimit(1).minimumScaleFactor(0.6) }
                .accessibilityHidden(true)
            if let third {
                let also = line.contains { Availability.shared.pokemon(in: third).contains($0) }
                Text("Also in \(third.name)").font(.caption).lineLimit(1).minimumScaleFactor(0.7).opacity(also ? 0.85 : 0)
                    .accessibilityHidden(!also)
            }
        }
        .foregroundStyle(Color.ink)
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { TypeFill(pokemonID: last?.id ?? 0) }
        .clipShape(.rect(cornerRadius: 16))
        .opacity(line.allSatisfy(owned.contains) ? 0.5 : 1)
    }

    private var check: some View {
        Image(systemName: "checkmark").font(.system(size: 9, weight: .black)).foregroundStyle(Color.black)
            .frame(width: 18, height: 18).background(.white, in: .circle)
    }
}
