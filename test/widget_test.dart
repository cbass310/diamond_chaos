import 'package:diamond_chaos/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('DiamondChaosApp boots with Scorebug, Pitch Selector, Fielding, and Batting HUDs', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const DiamondChaosApp());
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byKey(const Key('retro_scorebug')), findsOneWidget);
    expect(find.byKey(const Key('pitch_selector_panel')), findsOneWidget);
    expect(find.byKey(const Key('pitch_target_pad')), findsOneWidget);
    expect(find.byKey(const Key('pitch_accuracy_meter')), findsOneWidget);
    expect(find.byKey(const Key('fielding_overlay_panel')), findsOneWidget);
    expect(find.byKey(const Key('assisted_fielding_toggle')), findsOneWidget);
    expect(find.byKey(const Key('batting_controls_panel')), findsOneWidget);
    expect(find.byKey(const Key('load_and_fire_toggle')), findsOneWidget);
    expect(find.byKey(const Key('hr_derby_toggle')), findsOneWidget);
    expect(find.text('DIAMOND CHAOS'), findsOneWidget);
    expect(find.text('CONTACT'), findsOneWidget);
    expect(find.text('POWER'), findsOneWidget);
  });
}
