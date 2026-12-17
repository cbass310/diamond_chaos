import 'package:diamond_chaos/game/diamond_chaos_game.dart';
import 'package:diamond_chaos/main.dart';
import 'package:diamond_chaos/sim/at_bat_controller.dart';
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

  testWidgets('GameScreen displays context-aware HUD overlays per phase', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final game = DiamondChaosGame(windupDuration: 0.0, autoAdvanceDelay: null);
    await tester.pumpWidget(DiamondChaosApp(game: game));
    await tester.pump(const Duration(milliseconds: 50));

    // 1. Pitching phase: Scorebug, Ticker & Pitch Selector visible; Batting & Fielding hidden.
    expect(find.byKey(const Key('retro_scorebug')), findsOneWidget);
    expect(find.byKey(const Key('broadcast_ticker')), findsOneWidget);
    expect(find.byKey(const Key('pitch_selector_panel')), findsOneWidget);
    expect(find.byKey(const Key('pitch_target_pad')), findsOneWidget);
    expect(find.byKey(const Key('pitch_accuracy_meter')), findsOneWidget);
    expect(find.byKey(const Key('batting_controls_panel')), findsNothing);
    expect(find.byKey(const Key('fielding_overlay_panel')), findsNothing);

    // 2. Pitch in flight (batting): Batting Controls visible; Pitch Selector & Fielding hidden.
    game.startPitch(targetX: 0.0, targetZ: 2.5);
    await tester.pump();
    expect(game.controller.phase, equals(AtBatPhase.pitchInFlight));
    expect(find.byKey(const Key('batting_controls_panel')), findsOneWidget);
    expect(find.byKey(const Key('load_and_fire_toggle')), findsOneWidget);
    expect(find.byKey(const Key('hr_derby_toggle')), findsOneWidget);
    expect(find.byKey(const Key('pitch_selector_panel')), findsNothing);
    expect(find.byKey(const Key('fielding_overlay_panel')), findsNothing);

    // 3. Ball in play (fielding): Fielding Overlay visible; Pitch Selector & Batting hidden.
    game.update(game.controller.activePitch!.flightTime);
    game.triggerSwing(powerSwing: false);
    await tester.pump();
    expect(game.controller.phase, equals(AtBatPhase.ballInPlay));
    expect(find.byKey(const Key('fielding_overlay_panel')), findsOneWidget);
    expect(find.byKey(const Key('assisted_fielding_toggle')), findsOneWidget);
    expect(find.byKey(const Key('pitch_selector_panel')), findsNothing);
    expect(find.byKey(const Key('batting_controls_panel')), findsNothing);
  });

  testWidgets('HudSafeFrame clamps HUD inside a centered 16:9 area on ultrawide monitors', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(2560, 1080);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(DiamondChaosApp(game: DiamondChaosGame()));
    await tester.pump(const Duration(milliseconds: 50));

    final frameRect = tester.getRect(
      find.byKey(const Key('hud_safe_frame_box')),
    );
    expect(frameRect.width, closeTo(1080 * 16 / 9, 0.5));
    expect(frameRect.left, closeTo((2560 - 1920) / 2, 0.5));
    expect(frameRect.right, closeTo(2560 - (2560 - 1920) / 2, 0.5));

    // Scorebug stays inside the centered 16:9 safe zone rather than hugging x=0.
    final scorebugRect = tester.getRect(find.byKey(const Key('retro_scorebug')));
    expect(scorebugRect.left, greaterThanOrEqualTo(frameRect.left));
    expect(scorebugRect.right, lessThanOrEqualTo(frameRect.right));
  });
}
