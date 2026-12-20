import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:poketracker/models/game.dart';
import 'package:poketracker/models/odds.dart';

void main() {
  test('Shared odds vectors', () {
    expect(
      oddsTable,
      jsonDecode(File('../shared/data/odds.json').readAsStringSync()),
    );
    for (final v in jsonDecode(
      File('../shared/data/odds-vectors.json').readAsStringSync(),
    )['vectors']) {
      final o = OddsCalculator.odds(
        Game.values.byName(v['game']),
        HuntMethod.values.byName(v['method']),
        HuntSettings.fromJson(v['settings']),
        v['chain'],
      );
      expect(
        o.probability,
        closeTo(v['p'], v['p'] * 1e-12),
        reason: v.toString(),
      );
      expect(o.isApproximate, v['approximate']);
    }
  });
}
