// Every case of apple/PokeTrackerTests/OddsTests.swift (OddsTests and HuntTests), so the Windows
// odds match iOS exactly. Expected values are from Serebii and ShinyHunt.com.
import 'package:flutter_test/flutter_test.dart';
import 'package:poketracker/models/backup.dart';
import 'package:poketracker/models/game.dart';
import 'package:poketracker/models/hunt.dart';
import 'package:poketracker/models/odds.dart';
import 'package:poketracker/models/pokedex.dart';

double oneIn(Game game, HuntMethod method, {int chain = 0, void Function(HuntSettings s)? configure}) {
  final s = HuntSettings();
  configure?.call(s);
  return OddsCalculator.odds(game, method, s, chain).oneIn;
}

void close(double actual, double expected, double accuracy, [String? reason]) =>
    expect(actual, closeTo(expected, accuracy), reason: reason);

void main() {
  group('OddsTests', () {
    test('base odds', () {
      close(oneIn(Game.gold, HuntMethod.randomEncounter), 8192, 0.5);
      close(oneIn(Game.platinum, HuntMethod.randomEncounter), 8192, 0.5);
      close(oneIn(Game.x, HuntMethod.randomEncounter), 4096, 0.5);
      close(oneIn(Game.scarlet, HuntMethod.randomEncounter), 4096, 0.5);
      close(oneIn(Game.legendsZA, HuntMethod.randomEncounter), 4096, 0.5);
    });

    test('shiny charm', () {
      expect(Game.black.hasShinyCharm, isFalse);
      close(oneIn(Game.black2, HuntMethod.randomEncounter, configure: (s) => s.shinyCharm = true), 2730.7, 1);
      close(oneIn(Game.sword, HuntMethod.randomEncounter, configure: (s) => s.shinyCharm = true), 1365.7, 1);
      // BDSP: the charm only helps eggs.
      close(oneIn(Game.brilliantDiamond, HuntMethod.randomEncounter, configure: (s) => s.shinyCharm = true), 4096, 0.5);
      close(oneIn(Game.brilliantDiamond, HuntMethod.masuda, configure: (s) => s.shinyCharm = true), 512.4, 1);
      // Scarlet/Violet fixed encounters and raids can't be boosted.
      close(oneIn(Game.scarlet, HuntMethod.softReset, configure: (s) => s.shinyCharm = true), 4096, 0.5);
      close(oneIn(Game.violet, HuntMethod.teraRaid, configure: (s) => s.shinyCharm = true), 4096, 0.5);
    });

    test('masuda', () {
      close(oneIn(Game.diamond, HuntMethod.masuda), 1638.6, 1);
      close(oneIn(Game.black, HuntMethod.masuda), 1365.8, 1);
      close(oneIn(Game.black2, HuntMethod.masuda, configure: (s) => s.shinyCharm = true), 1024.4, 1);
      close(oneIn(Game.x, HuntMethod.masuda), 683.1, 1);
      close(oneIn(Game.scarlet, HuntMethod.masuda, configure: (s) => s.shinyCharm = true), 512.4, 1);
    });

    test('gen 2 shiny parent', () {
      close(oneIn(Game.crystal, HuntMethod.breeding, configure: (s) => s.shinyParent = true), 64, 0.01);
      close(oneIn(Game.crystal, HuntMethod.breeding), 8192, 0.5);
    });

    test('Poké Radar DPPt', () {
      close(oneIn(Game.platinum, HuntMethod.pokeRadar, chain: 0), 8192, 1);
      close(oneIn(Game.platinum, HuntMethod.pokeRadar, chain: 40), 199.8, 0.5);
      close(oneIn(Game.platinum, HuntMethod.pokeRadar, chain: 99), 199.8, 0.5);
    });

    test('Poké Radar BDSP', () {
      const table = {
        0: 4096.0,
        1: 3855.0,
        10: 2521.0,
        16: 2048.0,
        29: 1456.0,
        30: 1310.0,
        35: 1192.0,
        36: 993.0,
        37: 799.0,
        38: 400.0,
        39: 200.0,
        40: 99.0,
        100: 99.0,
      };
      table.forEach(
        (chain, expected) =>
            close(oneIn(Game.shiningPearl, HuntMethod.pokeRadar, chain: chain), expected, 1.5, 'chain $chain'),
      );
    });

    test('chain fishing', () {
      close(oneIn(Game.x, HuntMethod.chainFishing, chain: 0), 4096, 0.5);
      close(oneIn(Game.x, HuntMethod.chainFishing, chain: 20), 100.4, 0.5);
      close(oneIn(Game.x, HuntMethod.chainFishing, chain: 50), 100.4, 0.5);
    });

    test('SOS', () {
      close(oneIn(Game.moon, HuntMethod.sosChain, chain: 10), 4096, 0.5);
      close(oneIn(Game.moon, HuntMethod.sosChain, chain: 11), 819.4, 1);
      close(oneIn(Game.moon, HuntMethod.sosChain, chain: 31, configure: (s) => s.shinyCharm = true), 273.6, 1);
    });

    test("Let's Go catch combo", () {
      close(oneIn(Game.letsGoEevee, HuntMethod.catchCombo, chain: 0, configure: (s) => s.lure = true), 2048, 1);
      close(oneIn(Game.letsGoEevee, HuntMethod.catchCombo, chain: 11), 1024, 1);
      close(oneIn(Game.letsGoEevee, HuntMethod.catchCombo, chain: 21), 512, 1);
      close(oneIn(Game.letsGoEevee, HuntMethod.catchCombo, chain: 31), 341.5, 1);
      close(
        oneIn(
          Game.letsGoEevee,
          HuntMethod.catchCombo,
          chain: 31,
          configure: (s) {
            s.shinyCharm = true;
            s.lure = true;
          },
        ),
        273.6,
        1,
      );
    });

    test('Sword/Shield', () {
      close(oneIn(Game.sword, HuntMethod.numberBattled, chain: 0), 4096, 0.5);
      close(oneIn(Game.sword, HuntMethod.numberBattled, chain: 500, configure: (s) => s.shinyCharm = true), 512.4, 1);
      close(oneIn(Game.sword, HuntMethod.dynamaxAdventure), 300, 0.01);
      close(oneIn(Game.sword, HuntMethod.dynamaxAdventure, configure: (s) => s.shinyCharm = true), 100, 0.01);
      close(oneIn(Game.shield, HuntMethod.maxRaid, configure: (s) => s.shinyCharm = true), 4096, 0.5);
    });

    test('Legends: Arceus', () {
      close(
        oneIn(
          Game.legendsArceus,
          HuntMethod.randomEncounter,
          configure: (s) => s.researchLevel = ResearchLevel.level10,
        ),
        2048.3,
        1,
      );
      close(
        oneIn(
          Game.legendsArceus,
          HuntMethod.randomEncounter,
          configure: (s) {
            s.researchLevel = ResearchLevel.perfect;
            s.shinyCharm = true;
          },
        ),
        585.6,
        1,
      );
      close(oneIn(Game.legendsArceus, HuntMethod.massOutbreak), 158.0, 1);
      close(
        oneIn(
          Game.legendsArceus,
          HuntMethod.massOutbreak,
          configure: (s) {
            s.researchLevel = ResearchLevel.perfect;
            s.shinyCharm = true;
          },
        ),
        128.5,
        1,
      );
      close(oneIn(Game.legendsArceus, HuntMethod.massiveMassOutbreak), 315.5, 1);
      close(
        oneIn(
          Game.legendsArceus,
          HuntMethod.massiveMassOutbreak,
          configure: (s) {
            s.researchLevel = ResearchLevel.perfect;
            s.shinyCharm = true;
          },
        ),
        216.1,
        1,
      );
    });

    test('Scarlet/Violet', () {
      close(oneIn(Game.scarlet, HuntMethod.massOutbreak, chain: 29), 4096, 0.5);
      close(oneIn(Game.scarlet, HuntMethod.massOutbreak, chain: 30), 2048.3, 1);
      close(oneIn(Game.scarlet, HuntMethod.massOutbreak, chain: 60), 1365.7, 1);
      close(oneIn(Game.violet, HuntMethod.randomEncounter, configure: (s) => s.sparklingPower = 3), 1024.4, 1);
      // Best wild odds: outbreak 60+, Sparkling Power 3, Shiny Charm = 1/512.
      close(
        oneIn(
          Game.violet,
          HuntMethod.massOutbreak,
          chain: 60,
          configure: (s) {
            s.sparklingPower = 3;
            s.shinyCharm = true;
          },
        ),
        512.4,
        1,
      );
    });

    test('Legends: Z-A', () {
      close(oneIn(Game.legendsZA, HuntMethod.randomEncounter, configure: (s) => s.shinyCharm = true), 1024.4, 1);
      close(oneIn(Game.legendsZA, HuntMethod.hyperspace, configure: (s) => s.sparklingPower = 2), 1365.7, 1);
      close(
        oneIn(
          Game.legendsZA,
          HuntMethod.hyperspace,
          configure: (s) {
            s.sparklingPower = 3;
            s.shinyCharm = true;
          },
        ),
        585.6,
        1,
      );
    });

    test('approximate methods', () {
      final s = HuntSettings();
      expect(OddsCalculator.odds(Game.omegaRuby, HuntMethod.dexNav, s, 0).isApproximate, isTrue);
      expect(OddsCalculator.odds(Game.ultraSun, HuntMethod.ultraWormhole, s, 0).isApproximate, isTrue);
      expect(OddsCalculator.odds(Game.sun, HuntMethod.sosChain, s, 0).isApproximate, isFalse);
    });

    test('every game and method has odds', () {
      for (final game in Game.values) {
        expect(game.methods, isNotEmpty, reason: game.displayName);
        for (final method in game.methods) {
          for (final chain in [0, 15, 40, 600]) {
            final s = HuntSettings(
              shinyCharm: true,
              lure: true,
              sparklingPower: 3,
              researchLevel: ResearchLevel.perfect,
            );
            final o = OddsCalculator.odds(game, method, s, chain);
            expect(o.probability > 0 && o.probability <= 1, isTrue, reason: '$game $method $chain');
          }
        }
      }
    });

    test('cumulative chance', () {
      const o = Odds(probability: 1.0 / 4096);
      expect(o.chance(0), 0);
      close(o.chance(4096), 0.632, 0.001);
      expect(o.encountersForChance(0.5), 2839);
      expect(o.label, '1/4096');
      expect(const Odds(probability: 1.0 / 99.9, isApproximate: true).label, '≈1/100');
    });
  });

  group('HuntTests', () {
    test('counter and chain', () {
      final hunt = Hunt(pokemonID: 25, game: Game.moon, method: HuntMethod.sosChain);
      hunt.addEncounters(1);
      hunt.addEncounters(1);
      expect(hunt.encounters, 2);
      expect(hunt.chain, 2);
      hunt.breakChain();
      expect(hunt.chain, 0);
      expect(hunt.encounters, 2);
      hunt.addEncounters(-5);
      expect(hunt.encounters, 0);
    });

    test('no chain for plain methods', () {
      final hunt = Hunt(pokemonID: 25, game: Game.scarlet, method: HuntMethod.randomEncounter);
      hunt.addEncounters(10);
      expect(hunt.chain, 0);
      expect(hunt.chainLabel, isNull);
    });

    test('horde steps by five', () {
      expect(Hunt(pokemonID: 25, game: Game.x, method: HuntMethod.horde).increment, 5);
    });

    test('phase then target', () {
      final hunt = Hunt(pokemonID: 25, game: Game.scarlet, method: HuntMethod.randomEncounter);
      hunt.addEncounters(300);
      final phase = hunt.recordShiny(pokemonID: 26, isTarget: false);
      expect(phase.isPhase, isTrue);
      expect(phase.encounters, 300);
      expect(phase.phaseOfPokemonID, 25);
      expect(hunt.isActive, isTrue);
      hunt.addEncounters(200);
      expect(hunt.phaseEncounters, 200);
      final target = hunt.recordShiny(pokemonID: 25, isTarget: true, nickname: 'Sparky');
      expect(target.isPhase, isFalse);
      expect(target.encounters, 200);
      expect(target.totalHuntEncounters, 500);
      expect(hunt.isActive, isFalse);
    });

    test('settings round trip', () {
      final s = HuntSettings(shinyCharm: true, sparklingPower: 2);
      final hunt = Hunt(pokemonID: 1, game: Game.violet, method: HuntMethod.massOutbreak, settings: s);
      expect(Hunt.fromJson(hunt.toJson()).settings, s);
    });

    test('backup round trip', () {
      final hunt = Hunt(pokemonID: 25, game: Game.scarlet, method: HuntMethod.masuda);
      hunt.addEncounters(42);
      final record = hunt.recordShiny(pokemonID: 25, isTarget: true, nickname: 'Zap', notes: 'n');
      final loaded = Backup.load(Backup(hunts: [hunt], shinies: [record]).encode());
      expect(loaded.hunts.first.encounters, 42);
      expect(loaded.hunts.first.methodRaw, 'masuda');
      expect(loaded.shinies.first.nickname, 'Zap');
      expect(loaded.shinies.first.huntID, hunt.id);
    });

    test('pokedex search', () {
      final dex = Pokedex(const [
        PokemonEntry(id: 25, dex: 25, name: 'Pikachu', generation: 1),
        PokemonEntry(id: 26, dex: 26, name: 'Raichu', generation: 1),
        PokemonEntry(id: 10100, dex: 26, name: 'Raichu', form: 'Alolan Form', generation: 1),
      ]);
      expect(dex.search('pika').map((e) => e.id), [25]);
      expect(dex.search('#26').map((e) => e.id), [26, 10100]);
      expect(dex.search('alolan').map((e) => e.id), [10100]);
      expect(dex.name(10100), 'Raichu (Alolan)');
    });
  });

  group('Area hunts', () {
    test('shares scale rates and fill unknown ones', () {
      final shares = Hunt.shares([
        AreaSlot(pokemonID: 1, rate: 30),
        AreaSlot(pokemonID: 2, rate: 20),
        AreaSlot(pokemonID: 3),
      ]);
      close(shares[1]!, 0.3, 1e-9);
      close(shares[3]!, 0.5, 1e-9);
      final equal = Hunt.shares([AreaSlot(pokemonID: 1), AreaSlot(pokemonID: 2)]);
      close(equal[1]!, 0.5, 1e-9);
    });

    test('taps, target odds, found targets', () {
      final hunt = Hunt(pokemonID: 1, game: Game.scarlet, method: HuntMethod.randomEncounter)
        ..slots = [AreaSlot(pokemonID: 1, isTarget: true, rate: 25), AreaSlot(pokemonID: 2, rate: 75)];
      hunt.tap(1);
      hunt.tap(2, 3);
      hunt.tap(1, -5);
      expect(hunt.encounters, 3);
      expect(hunt.slots.first.count, 0);
      close(hunt.targetOdds!.oneIn, 4 * 4096, 1);
      final r = hunt.recordShiny(pokemonID: 2, isTarget: false);
      expect(r.isPhase, isTrue);
      expect(r.phaseOfPokemonID, 1);
      expect(r.speciesEncounters, 3);
      final t = hunt.recordShiny(pokemonID: 1, isTarget: true, complete: false);
      expect(t.isPhase, isFalse);
      expect(hunt.slots.first.found, isTrue);
      expect(hunt.isActive, isTrue);
    });

    test('no targets: shinies are not phases', () {
      final hunt = Hunt(pokemonID: 1, game: Game.scarlet, method: HuntMethod.randomEncounter)
        ..slots = [AreaSlot(pokemonID: 1), AreaSlot(pokemonID: 2)];
      expect(hunt.targetOdds, isNull);
      expect(hunt.recordShiny(pokemonID: 2, isTarget: false, complete: false).isPhase, isFalse);
    });
  });
}
