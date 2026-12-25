import 'dart:convert';
import 'dart:io';

Map oddsTable = jsonDecode(File('assets/odds.json').readAsStringSync());
final games = {for (final g in oddsTable['games']) g['id']: g as Map};
// Port of apple/PokeTracker/Models/Game.swift and HuntMethod.swift (names, generations, methods).
// Raw names are the Swift enum cases: backups use them.

/// Raw name → name in the chosen language; empty in English.
Map<String, String> gameNamesNow = {};

enum Game {
  gold('Gold', 2),
  silver('Silver', 2),
  crystal('Crystal', 2),
  ruby('Ruby', 3),
  sapphire('Sapphire', 3),
  emerald('Emerald', 3),
  fireRed('FireRed', 3),
  leafGreen('LeafGreen', 3),
  colosseum('Colosseum', 3),
  xd('XD: Gale of Darkness', 3),
  diamond('Diamond', 4),
  pearl('Pearl', 4),
  platinum('Platinum', 4),
  heartGold('HeartGold', 4),
  soulSilver('SoulSilver', 4),
  black('Black', 5),
  white('White', 5),
  black2('Black 2', 5),
  white2('White 2', 5),
  x('X', 6),
  y('Y', 6),
  omegaRuby('Omega Ruby', 6),
  alphaSapphire('Alpha Sapphire', 6),
  sun('Sun', 7),
  moon('Moon', 7),
  ultraSun('Ultra Sun', 7),
  ultraMoon('Ultra Moon', 7),
  letsGoPikachu("Let's Go, Pikachu!", 7),
  letsGoEevee("Let's Go, Eevee!", 7),
  sword('Sword', 8),
  shield('Shield', 8),
  brilliantDiamond('Brilliant Diamond', 8),
  shiningPearl('Shining Pearl', 8),
  legendsArceus('Legends: Arceus', 8),
  scarlet('Scarlet', 9),
  violet('Violet', 9),
  legendsZA('Legends: Z-A', 9);

  const Game(this.english, this.generation);

  final String english;
  String get displayName => gameNamesNow[name] ?? english;
  final int generation;

  String get raw => name;

  static Game? fromRaw(String? raw) {
    for (final g in values) {
      if (g.name == raw) return g;
    }
    return null;
  }

  /// Base odds denominator: 1/8192 up to Gen 5, 1/4096 from Gen 6 on.
  Map get table => games[raw]!;
  double get baseOdds => table['baseOdds'].toDouble();
  int get charmRolls => table['charmRolls'];
  bool get hasShinyCharm => charmRolls > 0;

  /// Pokémon roam the overworld, so random encounters are called "Overworld".
  bool get isOpenWorld => const [legendsArceus, scarlet, violet, legendsZA].contains(this);

  /// The hunting methods that exist in this game, in the iOS order.
  List<HuntMethod> get methods => [for (final e in table['methods']) HuntMethod.values.byName(e['method'])];

  /// Games grouped by generation, newest first, for pickers.
  static List<(int, List<Game>)> get byGeneration {
    final gens = values.map((g) => g.generation).toSet().toList()..sort((a, b) => b - a);
    return [for (final gen in gens) (gen, values.where((g) => g.generation == gen).toList())];
  }
}

enum HuntMethod {
  randomEncounter('Random Encounters'),
  softReset('Soft Resets'),
  runAway('Run Away'),
  fossil('Fossil Revival'),
  breeding('Breeding'),
  masuda('Masuda Method'),
  pokeRadar('Poké Radar'),
  chainFishing('Chain Fishing'),
  friendSafari('Friend Safari'),
  horde('Horde Encounters'),
  dexNav('DexNav'),
  sosChain('SOS Chaining'),
  islandScan('Island Scan'),
  ultraWormhole('Ultra Wormhole'),
  pokePelago('Poké Pelago'),
  catchCombo('Catch Combo'),
  numberBattled('Number Battled'),
  dynamaxAdventure('Dynamax Adventures'),
  maxRaid('Max Raid Battles'),
  grandUnderground('Grand Underground'),
  massOutbreak('Mass Outbreak'),
  massiveMassOutbreak('Massive Mass Outbreak'),
  teraRaid('Tera Raid Battles'),
  hyperspace('Hyperspace Lumiose');

  const HuntMethod(this.displayName);

  final String displayName;

  String get raw => name;

  static HuntMethod? fromRaw(String? raw) {
    for (final m in values) {
      if (m.name == raw) return m;
    }
    return null;
  }

  String nameIn(Game game) => this == randomEncounter && game.isOpenWorld ? 'Overworld' : displayName;

  /// The count that raises the odds, if the method has one ("Chain", "Combo", "Battled", "Cleared").
  String? chainLabelIn(Game game) {
    if (this == massOutbreak && game == Game.legendsArceus) return null;
    return _chainLabel;
  }

  String? get _chainLabel => switch (this) {
    pokeRadar || chainFishing || sosChain || dexNav => 'Chain',
    catchCombo => 'Combo',
    numberBattled => 'Battled',
    massOutbreak => 'Cleared',
    _ => null,
  };

  /// Whether the count can break (Number Battled and outbreak clears never reset).
  bool get chainCanBreak => switch (this) {
    numberBattled || massOutbreak => false,
    _ => _chainLabel != null,
  };

  int get defaultIncrement => this == horde ? 5 : 1;
}

/// Where a caught Pokémon is kept: a game, or Pokémon HOME. Raw value: a game's raw name or "home".
class Location {
  const Location.game(Game this.game) : isHome = false;
  const Location.home() : game = null, isHome = true;

  final Game? game;
  final bool isHome;

  static const homeRaw = 'home';

  static Location? fromRaw(String? raw) {
    if (raw == homeRaw) return const Location.home();
    final g = Game.fromRaw(raw);
    return g == null ? null : Location.game(g);
  }

  String get raw => isHome ? homeRaw : game!.raw;

  String get displayName => isHome ? 'Pokémon HOME' : game!.displayName;

  @override
  bool operator ==(Object other) => other is Location && other.raw == raw;

  @override
  int get hashCode => raw.hashCode;

  /// Every place a Pokémon can be: games, then HOME.
  static List<Location> get all => [for (final g in Game.values) Location.game(g), const Location.home()];
}
