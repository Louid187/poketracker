import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:poketracker/models/pokedex.dart';

void main() {
  test('assets/pokedex.json is the same as shared/data/pokedex.json', () {
    final copy = File('assets/pokedex.json').readAsStringSync();
    final shared = File('../shared/data/pokedex.json').readAsStringSync();
    expect(
      copy == shared,
      isTrue,
      reason: 'Copy shared/data/pokedex.json to flutter/assets/ (tools/build_pokedex.py does it).',
    );
    expect(Pokedex.fromJsonString(copy).entries.length, greaterThan(1000));
  });
}
