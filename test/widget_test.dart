import 'package:diamond_chaos/game/diamond_chaos_game.dart';
import 'package:diamond_chaos/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('DiamondChaosApp boots into PreGameScreen matchup by default', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(const DiamondChaosApp());
    await tester.pump();

    expect(find.byKey(const Key('away_team_card')), findsOneWidget);
    expect(find.byKey(const Key('home_team_card')), findsOneWidget);
    expect(find.byKey(const Key('ballpark_preview_card')), findsOneWidget);
    expect(find.byKey(const Key('sim_game_button')), findsOneWidget);
    expect(find.byKey(const Key('play_game_button')), findsOneWidget);
  });

  testWidgets('DiamondChaosApp launches GameScreen with all 4 HUD overlays when game is supplied', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(DiamondChaosApp(game: DiamondChaosGame()));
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
  });
}
