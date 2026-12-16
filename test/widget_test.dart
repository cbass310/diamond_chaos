import 'package:diamond_chaos/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('DiamondChaosApp boots with retro scorebug, pitch selector, and swing HUD', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const DiamondChaosApp());
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byKey(const Key('retro_scorebug')), findsOneWidget);
    expect(find.byKey(const Key('pitch_selector_panel')), findsOneWidget);
    expect(find.byKey(const Key('batting_controls_panel')), findsOneWidget);
    expect(find.byKey(const Key('pitch_accuracy_meter')), findsOneWidget);
    expect(find.text('DIAMOND CHAOS'), findsOneWidget);
    expect(find.text('CONTACT'), findsOneWidget);
    expect(find.text('POWER'), findsOneWidget);
  });
}
