// Port of apple/PokeTracker/Models/Odds.swift. Must give exactly the iOS numbers
// (test/odds_test.dart ports every case of OddsTests.swift).
import 'dart:math' as math;

import 'game.dart';

/// Species Research level in Legends: Arceus.
enum ResearchLevel {
  none('Below 10', 0),
  level10('Level 10', 1),
  perfect('Perfect', 3);

  const ResearchLevel(this.displayName, this.rolls);
  final String displayName;
  final int rolls;
}

/// The odds modifiers a hunt is set up with. Only the ones that apply to the hunt's game and method are shown.
class HuntSettings {
  HuntSettings({
    this.shinyCharm = false,
    this.lure = false,
    this.sparklingPower = 0,
    this.researchLevel = ResearchLevel.none,
    this.diglettBonus = false,
    this.shinyParent = false,
  });

  bool shinyCharm;

  /// Let's Go: Lure active.
  bool lure;

  /// Scarlet/Violet and Legends: Z-A: Sparkling Power level 0–3.
  int sparklingPower;

  /// Legends: Arceus.
  ResearchLevel researchLevel;

  /// BDSP Grand Underground: Diglett bonus active.
  bool diglettBonus;

  /// Gen 2 breeding: one parent is shiny.
  bool shinyParent;

  HuntSettings copy() => HuntSettings.fromJson(toJson());

  factory HuntSettings.fromJson(Map<String, dynamic>? j) => j == null
      ? HuntSettings()
      : HuntSettings(
          shinyCharm: j['shinyCharm'] as bool? ?? false,
          lure: j['lure'] as bool? ?? false,
          sparklingPower: (j['sparklingPower'] as num? ?? 0).toInt(),
          researchLevel:
              ResearchLevel.values.where((r) => r.name == j['researchLevel']).firstOrNull ?? ResearchLevel.none,
          diglettBonus: j['diglettBonus'] as bool? ?? false,
          shinyParent: j['shinyParent'] as bool? ?? false,
        );

  /// Every key is written: Swift's synthesized decoder needs them all.
  Map<String, dynamic> toJson() => {
    'shinyCharm': shinyCharm,
    'lure': lure,
    'sparklingPower': sparklingPower,
    'researchLevel': researchLevel.name,
    'diglettBonus': diglettBonus,
    'shinyParent': shinyParent,
  };

  @override
  bool operator ==(Object other) => other is HuntSettings && other.toJson().toString() == toJson().toString();

  @override
  int get hashCode => toJson().toString().hashCode;
}

/// Which settings make sense for a game and method.
enum SettingOption { shinyCharm, lure, sparklingPower, researchLevel, diglettBonus, shinyParent }

/// The chance of a single encounter being shiny.
class Odds {
  const Odds({required this.probability, this.isApproximate = false});

  /// Probability per encounter, 0…1.
  final double probability;

  /// True when the real odds depend on things the app doesn't track.
  final bool isApproximate;

  /// The odds as "1 in N".
  double get oneIn => 1 / probability;

  /// "1/4096", "1/1366", "≈1/100".
  String get label {
    final n = oneIn;
    final text = n >= 10 ? n.round().toString() : n.toStringAsFixed(1);
    return '${isApproximate ? '≈' : ''}1/$text';
  }

  /// Chance of having found at least one shiny after [encounters] encounters at these odds.
  double chance(int encounters) {
    if (encounters <= 0) return 0;
    return 1 - math.pow(1 - probability, encounters).toDouble();
  }

  /// Encounters needed to reach the given cumulative chance (e.g. 0.5 for 50 %).
  int encountersForChance(double chance) {
    if (!(probability > 0 && probability < 1)) return 1;
    return (math.log(1 - chance) / math.log(1 - probability)).ceil();
  }

  @override
  bool operator ==(Object other) =>
      other is Odds && other.probability == probability && other.isApproximate == isApproximate;

  @override
  int get hashCode => Object.hash(probability, isApproximate);
}

/// Shiny odds for every game and method. Odds are built from "rolls": the game checks for a shiny
/// once per roll, each at 1/base. Sources: see docs/technical.md.
class OddsCalculator {
  static Set<SettingOption> options(Game game, HuntMethod method) {
    final o = <SettingOption>{};
    if (charmApplies(game, method)) o.add(SettingOption.shinyCharm);
    final letsGo = game == Game.letsGoPikachu || game == Game.letsGoEevee;
    final sv = game == Game.scarlet || game == Game.violet;
    final bdsp = game == Game.brilliantDiamond || game == Game.shiningPearl;
    if (letsGo && (method == HuntMethod.catchCombo || method == HuntMethod.randomEncounter)) {
      o.add(SettingOption.lure);
    } else if ((sv && (method == HuntMethod.randomEncounter || method == HuntMethod.massOutbreak)) ||
        (game == Game.legendsZA && method == HuntMethod.hyperspace)) {
      o.add(SettingOption.sparklingPower);
    } else if (game == Game.legendsArceus &&
        (method == HuntMethod.randomEncounter ||
            method == HuntMethod.massOutbreak ||
            method == HuntMethod.massiveMassOutbreak)) {
      o.add(SettingOption.researchLevel);
    } else if (bdsp && method == HuntMethod.grandUnderground) {
      o.add(SettingOption.diglettBonus);
    }
    if (game.generation == 2 && method == HuntMethod.breeding) o.add(SettingOption.shinyParent);
    return o;
  }

  /// Whether the Shiny Charm changes the odds for this game and method.
  static bool charmApplies(Game game, HuntMethod method) {
    if (!game.hasShinyCharm) return false;
    if (method == HuntMethod.maxRaid || method == HuntMethod.teraRaid) return false;
    if (method == HuntMethod.softReset && (game == Game.scarlet || game == Game.violet)) {
      return false; // fixed encounters can't be boosted in Scarlet/Violet
    }
    if (game == Game.brilliantDiamond || game == Game.shiningPearl) {
      return method == HuntMethod.breeding || method == HuntMethod.masuda; // BDSP: charm only works on eggs
    }
    return true;
  }

  static Odds odds(Game game, HuntMethod method, HuntSettings s, int chain) {
    final base = game.baseOdds;
    final applicable = options(game, method);
    final charm = applicable.contains(SettingOption.shinyCharm) && s.shinyCharm ? game.charmRolls : 0;

    Odds rolls(int extra, {bool approximate = false}) {
      final n = 1 + charm + extra;
      return Odds(probability: 1 - math.pow(1 - 1 / base, n).toDouble(), isApproximate: approximate);
    }

    final c = math.max(chain, 0);
    switch (method) {
      case HuntMethod.randomEncounter:
      case HuntMethod.softReset:
      case HuntMethod.runAway:
      case HuntMethod.fossil:
      case HuntMethod.islandScan:
      case HuntMethod.pokePelago:
        var extra = 0;
        if (applicable.contains(SettingOption.lure) && s.lure) extra += 1;
        if (applicable.contains(SettingOption.sparklingPower)) extra += _clampSparkling(s.sparklingPower);
        if (applicable.contains(SettingOption.researchLevel)) extra += s.researchLevel.rolls;
        return rolls(extra);
      case HuntMethod.breeding:
        if (game.generation == 2 && s.shinyParent) return const Odds(probability: 1.0 / 64);
        return rolls(0);
      case HuntMethod.masuda:
        // Gen 4: +4 rolls (5/8192). Gen 5 on: +5 rolls.
        return rolls(game.generation == 4 ? 4 : 5);
      case HuntMethod.pokeRadar:
        return _radarOdds(game, c, charm);
      case HuntMethod.chainFishing:
        // +2 rolls per consecutive catch, capped at a chain of 20.
        return rolls(2 * math.min(c, 20));
      case HuntMethod.friendSafari:
        return rolls(4);
      case HuntMethod.horde:
        // Odds are per Pokémon; each horde counts as 5 encounters.
        return rolls(0);
      case HuntMethod.dexNav:
        // Real odds also rise with the DexNav search level, which the app doesn't track.
        return rolls(0, approximate: true);
      case HuntMethod.sosChain:
        return rolls(
          c <= 10
              ? 0
              : c <= 20
              ? 4
              : c <= 30
              ? 8
              : 12,
        );
      case HuntMethod.ultraWormhole:
        // Real odds depend on wormhole distance and the Pokémon's rarity.
        return rolls(0, approximate: true);
      case HuntMethod.catchCombo:
        var extra = c <= 10
            ? 0
            : c <= 20
            ? 3
            : c <= 30
            ? 7
            : 11;
        if (s.lure) extra += 1;
        return rolls(extra);
      case HuntMethod.numberBattled:
        return rolls(
          c >= 500
              ? 5
              : c >= 300
              ? 4
              : c >= 200
              ? 3
              : c >= 100
              ? 2
              : c >= 50
              ? 1
              : 0,
        );
      case HuntMethod.dynamaxAdventure:
        return Odds(probability: charm > 0 ? 1.0 / 100 : 1.0 / 300);
      case HuntMethod.maxRaid:
      case HuntMethod.teraRaid:
        return rolls(0);
      case HuntMethod.grandUnderground:
        return rolls(s.diglettBonus ? 1 : 0);
      case HuntMethod.massOutbreak:
        if (game == Game.legendsArceus) return rolls(25 + s.researchLevel.rolls);
        final cleared = c >= 60
            ? 2
            : c >= 30
            ? 1
            : 0;
        return rolls(cleared + _clampSparkling(s.sparklingPower));
      case HuntMethod.massiveMassOutbreak:
        return rolls(12 + s.researchLevel.rolls);
      case HuntMethod.hyperspace:
        return rolls(_clampSparkling(s.sparklingPower));
    }
  }

  static int _clampSparkling(int level) => level.clamp(0, 3);

  /// Poké Radar chain odds, out of 65536.
  static Odds _radarOdds(Game game, int o, int charm) {
    switch (game) {
      case Game.brilliantDiamond:
      case Game.shiningPearl:
        final int v;
        if (o < 1) {
          v = 15;
        } else if (o < 30) {
          v = o + 15;
        } else if (o <= 35) {
          v = o + 19;
        } else {
          v = switch (o) {
            36 => 65,
            37 => 81,
            38 => 163,
            39 => 327,
            _ => 660,
          };
        }
        return Odds(probability: (v + 1) / 65536);
      case Game.x:
      case Game.y:
        // XY uses the Gen 4 curve at twice the rate (≈1/100 at chain 40); the Shiny Charm adds its rolls on top.
        final p = 2 * _gen4Radar(o) + charm / 4096;
        return Odds(probability: math.min(p, 1), isApproximate: true);
      default:
        return Odds(probability: _gen4Radar(o));
    }
  }

  static const _gen4Table = {
    27: 23,
    28: 25,
    29: 27,
    30: 29,
    31: 32,
    32: 36,
    33: 40,
    34: 46,
    35: 54,
    36: 65,
    37: 81,
    38: 109,
    39: 163,
  };

  static double _gen4Radar(int o) {
    final int v;
    if (o < 1) {
      v = 7;
    } else if (o <= 4) {
      v = 8;
    } else if (o <= 8) {
      v = 9;
    } else if (o <= 11) {
      v = 10;
    } else if (o <= 13) {
      v = 11;
    } else if (o <= 15) {
      v = 12;
    } else if (o <= 17) {
      v = 13;
    } else if (o <= 19) {
      v = 14;
    } else if (o <= 26) {
      v = o - 20 + 15;
    } else if (o <= 39) {
      v = _gen4Table[o]!;
    } else {
      v = 327;
    }
    return (v + 1) / 65536;
  }
}
