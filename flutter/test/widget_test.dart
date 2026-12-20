import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poketracker/main.dart';

void main() {
  testWidgets('opens on Collection and switches tabs', (tester) async {
    await tester.pumpWidget(const PokeTrackerApp());
    expect(find.widgetWithText(AppBar, 'Collection'), findsOneWidget);

    await tester.tap(find.text('Hunts'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Hunts'), findsOneWidget);
  });
}
