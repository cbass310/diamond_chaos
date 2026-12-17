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

  testWidgets('GameScreen displays MVP context-aware overlays with pitch-icon wheel and no corner clutter', (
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

    // 1. Pitching phase: Scorebug, Ticker & compact Pitch-Icon Wheel beside strike zone;
    //    no bottom-left pitch box, no corner swing buttons, no fielding UI.
    expect(find.byKey(const Key('viewport_16_9_frame')), findsOneWidget);
    expect(find.byKey(const Key('retro_scorebug')), findsOneWidget);
    expect(find.byKey(const Key('broadcast_ticker')), findsOneWidget);
    expect(find.byKey(const Key('pitch_icon_wheel')), findsOneWidget);
    expect(find.byKey(const Key('pitch_selector_panel')), findsNothing);
    expect(find.byKey(const Key('batting_controls_panel')), findsNothing);
    expect(find.byKey(const Key('fielding_overlay_panel')), findsNothing);

    // 2. Pitch in flight (batting): directional reticle active, NO corner swing buttons,
    //    NO Hitter's Eye text spoiler on scorebug, pitch wheel & fielding hidden.
    game.startPitch(targetX: 0.0, targetZ: 2.5);
    game.update(0.10);
    await tester.pump();
    expect(game.controller.phase, equals(AtBatPhase.pitchInFlight));
    expect(game.controller.hittersEye.isVisible, isTrue);
    expect(find.byKey(const Key('batting_reticle_canvas')), findsOneWidget);
    expect(find.byKey(const Key('batting_controls_panel')), findsNothing);
    expect(find.byKey(const Key('hitters_eye_badge')), findsNothing);
    expect(find.byKey(const Key('pitch_icon_wheel')), findsNothing);
    expect(find.byKey(const Key('fielding_overlay_panel')), findsNothing);

    // 3. Ball in play (fielding): Fielding Overlay appears; pitching & batting hidden.
    final remaining =
        game.controller.activePitch!.flightTime - game.controller.pitchElapsedTime;
    game.update(remaining);
    game.triggerSwing(powerSwing: false);
    await tester.pump();
    expect(game.controller.phase, equals(AtBatPhase.ballInPlay));
    expect(find.byKey(const Key('fielding_overlay_panel')), findsOneWidget);
    expect(find.byKey(const Key('assisted_fielding_toggle')), findsOneWidget);
    expect(find.byKey(const Key('pitch_icon_wheel')), findsNothing);
    expect(find.byKey(const Key('batting_reticle_canvas')), findsNothing);
  });

  testWidgets('GameScreen clamps viewport and HUD inside centered 16:9 AspectRatio on ultrawide monitors', (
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

    final viewportRect = tester.getRect(
      find.byKey(const Key('viewport_16_9_frame')),
    );
    expect(viewportRect.width, closeTo(1080 * 16 / 9, 0.5));
    expect(viewportRect.left, closeTo((2560 - 1920) / 2, 0.5));
    expect(viewportRect.right, closeTo(2560 - (2560 - 1920) / 2, 0.5));

    // Scorebug stays comfortably inset inside the centered 16:9 safe area.
    final scorebugRect = tester.getRect(find.byKey(const Key('retro_scorebug')));
    expect(scorebugRect.left, greaterThanOrEqualTo(viewportRect.left + 16));
    expect(scorebugRect.right, lessThanOrEqualTo(viewportRect.right - 16));
  });
}
