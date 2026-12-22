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
  static Map? entry(Game g, HuntMethod m) =>
      (g.table['methods'] as List).where((e) => e['method'] == m.raw).firstOrNull;
  static bool charmApplies(Game g, HuntMethod m) => entry(g, m)?['charm'] == true;
  static Set<SettingOption> options(Game g, HuntMethod m) => {
    if (charmApplies(g, m)) SettingOption.shinyCharm,
    for (final b in entry(g, m)?['bonuses'] ?? []) SettingOption.values.byName(b),
  };
  static List<int> points(Game g, HuntMethod m, int now) {
    final rule = entry(g, m)?['rule'];
    final List<int> changes = switch (rule?['type']) {
      'radar' => List.generate((oddsTable['radarCurves'][rule['curve']] as List).length, (i) => i),
      'chainLinear' => List.generate((rule['cap'] as int) + 1, (i) => i),
      'chainSteps' => [for (final row in rule['steps']) row[0] as int]..sort(),
      _ => [],
    };
    return [now, ...changes.where((n) => n > now)];
  }

  static Odds odds(Game g, HuntMethod m, HuntSettings s, int chain) {
    final e = entry(g, m);
    if (e == null) {
      return Odds(probability: 1 / g.baseOdds, isApproximate: true);
    }
    final r = e['rule'];
    final charm = s.shinyCharm && e['charm'] ? g.charmRolls : 0;
    final c = math.max(0, chain);
    num extra = 0;
    for (final id in e['bonuses'] ?? []) {
      final b = oddsTable['bonuses'][id];
      switch (id) {
        case 'shinyParent':
          if (s.shinyParent) return Odds(probability: 1 / b['fixedOneIn']);
        case 'sparklingPower':
          extra += s.sparklingPower.clamp(0, b['max']) * b['rollsPerLevel'];
        case 'researchLevel':
          extra += b['options'].firstWhere((o) => o['id'] == s.researchLevel.name)['rolls'];
        default:
          if (s.toJson()[id] == true) extra += b['rolls'];
      }
    }
    Odds result(num p) => Odds(probability: p.toDouble(), isApproximate: r['approximate'] ?? false);
    switch (r['type']) {
      case 'fixed':
        return result(1 / (charm > 0 ? (r['charmOneIn'] ?? r['oneIn']) : r['oneIn']));
      case 'radar':
        final curve = oddsTable['radarCurves'][r['curve']] as List;
        final num p = curve[math.min(c, curve.length - 1)] / 65536 * (r['multiplier'] ?? 1);
        return result(math.min(1, p + (r['charmAddsRolls'] == true ? charm / 4096 : 0)));
      case 'chainLinear':
        extra += r['perChain'] * math.min<int>(c, r['cap'] ?? c);
      case 'chainSteps':
        num bonus = 0;
        for (final step in r['steps']) {
          if (c >= step[0]) bonus = math.max<num>(bonus, step[1]);
        }
        extra += bonus;
      default:
        extra += r['extra'] ?? 0;
    }
    return result(1 - math.pow(1 - 1 / g.baseOdds, 1 + charm + extra));
  }
}
