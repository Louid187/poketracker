// Port of ShinyStats (apple/PokeTracker/Features/Stats/StatsView.swift).
import 'catalog.dart';
import 'caught_record.dart';
import 'game.dart';
import 'hunt.dart';

/// Shiny statistics, computed from shiny records and hunts.
class ShinyStats {
  /// [randomShinyExcluded]: games whose chance finds are left out of By Method.
  factory ShinyStats(List<CaughtRecord> records, List<Hunt> hunts, {Set<Game> randomShinyExcluded = const {}}) {
    final ids = hunts.map((h) => h.id).toSet();
    final manual = records.where((r) => !ids.contains(r.huntID)).toList();
    final counted = records.where((r) => r.encounters > 0 && !r.isChance).toList();
    final timed = [for (final r in records) ?r.knownDuration];

    List<(K, int)> grouped<K>(Iterable<K> keys, int Function((K, int), (K, int)) tie) {
      final m = <K, int>{};
      for (final k in keys) {
        m[k] = (m[k] ?? 0) + 1;
      }
      return [for (final e in m.entries) (e.key, e.value)]
        ..sort((a, b) => a.$2 != b.$2 ? b.$2.compareTo(a.$2) : tie(a, b));
    }

    // By the odds, not by the number: 2 outbreak resets are far less rare than 2 random encounters.
    final ranking = luckRanking(records);
    CaughtRecord? longest;
    for (final r in counted) {
      if (longest == null || r.encounters > longest.encounters) longest = r;
    }

    return ShinyStats._(
      totalShinies: records.length,
      phases: records.where((r) => r.isPhase).length,
      uniquePokemon: {for (final r in records) r.currentPokemonID}.length,
      activeHunts: hunts.where((h) => h.isActive).length,
      // Encounters: every hunt's count, plus shinies added by hand.
      totalEncounters:
          hunts.fold(0, (a, h) => a + h.encounters) +
          manual.where((r) => !r.isChance).fold(0, (a, r) => a + r.encounters),
      totalSeconds: hunts.fold(0.0, (a, h) => a + h.elapsed()) + manual.fold(0.0, (a, r) => a + (r.knownDuration ?? 0)),
      averageSeconds: timed.isEmpty ? null : timed.fold(0.0, (a, b) => a + b) / timed.length,
      averageEncounters: counted.isEmpty ? null : counted.fold(0, (a, r) => a + r.encounters) ~/ counted.length,
      ranking: ranking,
      longest: longest,
      byGame: grouped<Game>(records.map((r) => r.game), (a, b) => a.$1.displayName.compareTo(b.$1.displayName)),
      byLocation: !records.any((r) => r.currentlyInRaw != null)
          ? const []
          : grouped<String>(records.map((r) => r.location.displayName), (a, b) => a.$1.compareTo(b.$1)),
      byMethod: grouped<String>([
        for (final r in records)
          if (!(r.isChance && randomShinyExcluded.contains(r.game))) ?r.methodName,
      ], (a, b) => a.$1.compareTo(b.$1)),
    );
  }

  ShinyStats._({
    required this.totalShinies,
    required this.phases,
    required this.uniquePokemon,
    required this.activeHunts,
    required this.totalEncounters,
    required this.averageEncounters,
    required this.totalSeconds,
    required this.averageSeconds,
    required this.ranking,
    required this.longest,
    required this.byGame,
    required this.byMethod,
    required this.byLocation,
  });

  final int totalShinies;
  final int phases;
  final int uniquePokemon;
  final int activeHunts;
  final int totalEncounters;
  final int? averageEncounters;
  final double totalSeconds;

  /// Average time per shiny, over shinies with a known hunt time.
  final double? averageSeconds;

  /// Luckiest first.
  final List<(CaughtRecord, double)> ranking;
  CaughtRecord? get luckiest => ranking.firstOrNull?.$1;
  CaughtRecord? get unluckiest => (ranking.lastOrNull?.$2 ?? 1) < .5 ? ranking.last.$1 : null;

  /// The most encounters.
  final CaughtRecord? longest;
  final List<(Game, int)> byGame;
  final List<(String, int)> byMethod;

  /// Shinies per current place; empty while none has been moved.
  final List<(String, int)> byLocation;
}
