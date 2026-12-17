import 'dart:ui' as ui;

import 'package:diamond_chaos/game/baseball_component.dart';
import 'package:diamond_chaos/game/batter_component.dart';
import 'package:diamond_chaos/game/diamond_chaos_game.dart';
import 'package:diamond_chaos/game/field_projection.dart';
import 'package:diamond_chaos/game/fielder_component.dart';
import 'package:diamond_chaos/game/pitcher_component.dart';
import 'package:diamond_chaos/main.dart';
import 'package:diamond_chaos/sim/at_bat_controller.dart';
import 'package:diamond_chaos/sim/ballpark_config.dart';
import 'package:diamond_chaos/sim/fielding_controller.dart';
import 'package:flame/components.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void _renderComponent(Component component, Vector2 size) {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(
    recorder,
    ui.Rect.fromLTWH(0.0, 0.0, size.x, size.y),
  );
  component.render(canvas);
  final pic = recorder.endRecording();
  pic.dispose();
}

void main() {
  group('32-bit Flame components', () {
    test('BaseballComponent scales/fades ground shadow and renders Hitter\'s Eye glow', () {
      expect(
        BaseballComponent.shadowScaleForHeight(0.0),
        greaterThan(BaseballComponent.shadowScaleForHeight(15.0)),
      );
      expect(
        BaseballComponent.shadowScaleForHeight(15.0),
        greaterThan(BaseballComponent.shadowScaleForHeight(60.0)),
      );
      expect(
        BaseballComponent.shadowAlphaForHeight(0.0),
        greaterThan(BaseballComponent.shadowAlphaForHeight(15.0)),
      );
      expect(
        BaseballComponent.shadowAlphaForHeight(15.0),
        greaterThan(BaseballComponent.shadowAlphaForHeight(60.0)),
      );

      final proj = FieldProjection(viewportSize: Vector2(1280, 720));
      final ball = BallPhysics()
        ..launch(
          position: const Vec3(2.0, 40.0, 4.0),
          velocity: const Vec3(0.0, -120.0, -2.0),
        );

      for (final eyeColor in HittersEyeColor.values) {
        final comp = BaseballComponent(
          projection: proj,
          ball: ball,
          hittersEyeCallback: () => HittersEyeState(
            isVisible: true,
            color: eyeColor,
            windowStartSec: 0.05,
            windowEndSec: 0.25,
            intensity: 1.0,
          ),
        );
        comp.update(1.0 / 60.0);
        comp.update(1.0 / 60.0);
        _renderComponent(comp, Vector2(1280, 720));
        expect(comp.isVisible, isTrue);
      }
    });

    test('PitcherComponent, BatterComponent (with load), and 7 FielderComponents render cleanly', () {
      final proj = FieldProjection(viewportSize: Vector2(1280, 720));
      final pitcher = PitcherComponent(projection: proj);
      final batter = BatterComponent(projection: proj);
      final fielding = FieldingController();

      expect(pitcher.animState, equals(PitcherAnimState.idle));
      pitcher.triggerWindup(duration: 0.30);
      expect(pitcher.animState, equals(PitcherAnimState.windup));
      pitcher.update(0.15);
      _renderComponent(pitcher, Vector2(1280, 720));
      expect(pitcher.animProgress, closeTo(0.5, 1e-6));

      pitcher.update(0.20);
      expect(pitcher.animState, equals(PitcherAnimState.followThrough));
      _renderComponent(pitcher, Vector2(1280, 720));

      pitcher.update(0.50);
      expect(pitcher.animState, equals(PitcherAnimState.idle));

      // Batter Load-and-Fire -> Swing -> FollowThrough -> Idle.
      batter.triggerLoad();
      expect(batter.animState, equals(BatterAnimState.loading));
      batter.update(0.15);
      _renderComponent(batter, Vector2(1280, 720));

      batter.triggerSwing(powerSwing: true);
      expect(batter.animState, equals(BatterAnimState.swinging));
      expect(batter.isPowerSwing, isTrue);
      batter.update(0.10);
      _renderComponent(batter, Vector2(1280, 720));

      batter.update(0.15);
      expect(batter.animState, equals(BatterAnimState.followThrough));
      batter.update(0.50);
      expect(batter.animState, equals(BatterAnimState.idle));

      // All 7 defensive FielderComponents + BatterRunnerComponent render cleanly.
      final ball = BallPhysics()
        ..launch(
          position: const Vec3(0.0, 20.0, 2.0),
          velocity: const Vec3(-20.0, 90.0, -5.0),
        );
      fielding.startPlay(ball);
      fielding.update(0.25, ball);

      for (final pos in FielderPosition.values) {
        final comp = FielderComponent(
          projection: proj,
          fieldingController: fielding,
          position: pos,
        );
        _renderComponent(comp, Vector2(1280, 720));
      }

      final runner = BatterRunnerComponent(
        projection: proj,
        fieldingController: fielding,
      );
      runner.update(0.25);
      _renderComponent(runner, Vector2(1280, 720));
    });
  });

  group('Full pitch -> swing -> field/throw integration tests', () {
    testWidgets(
      'full cycle: Hitter\'s Eye tell -> ground ball -> assisted SS intercept -> Hold-to-Throw [E] green laser -> Out at 1st',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1280, 720);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final game = DiamondChaosGame(
          controller: AtBatController(batterVision: 95),
          windupDuration: 0.0,
          autoAdvanceDelay: null,
        );

        await tester.pumpWidget(DiamondChaosApp(game: game));
        await tester.pump(const Duration(milliseconds: 50));

        // 1. Select Curveball and throw to center of strike zone.
        await tester.tap(find.byKey(const Key('pitch_btn_curveball')));
        await tester.pump();
        game.startPitch(targetX: 0.0, targetZ: 2.5);
        await tester.pump();

        expect(game.controller.phase, equals(AtBatPhase.pitchInFlight));

        // 2. Advance into Hitter's Eye vision window: blue glow on baseball, NO text spoiler on scorebug!
        game.update(0.10);
        await tester.pump();
        expect(game.controller.hittersEye.isVisible, isTrue);
        expect(game.controller.hittersEye.color, equals(HittersEyeColor.blue));
        expect(find.byKey(const Key('hitters_eye_badge')), findsNothing);

        // 3. Position reticle slightly above ball + downward directional bias to hit a sharp grounder toward SS (-x)!
        game.moveReticleWorld(-0.12, 2.78);
        final remainingFlight =
            game.controller.activePitch!.flightTime -
            game.controller.pitchElapsedTime -
            0.030; // slightly early pull toward SS
        game.update(remainingFlight);
        await tester.pump();

        // Trigger Contact swing via Space key with downward grounder aim.
        game.triggerSwing(powerSwing: false, aimX: -0.25, aimZ: -0.65);
        await tester.pump();

        expect(game.controller.phase, equals(AtBatPhase.ballInPlay));
        expect(game.controller.lastSwing?.contactMade, isTrue);
        expect(game.controller.lastSwing!.launchAngleDeg!, lessThan(5.0));
        expect(game.lastTimingPopupLabel, equals('EARLY'));
        expect(
          game.fieldingController.phase,
          equals(FieldingPhase.trackingBall),
        );
        expect(find.byKey(const Key('fielding_overlay_panel')), findsOneWidget);
        expect(find.byKey(const Key('pitch_icon_wheel')), findsNothing);
        expect(find.byKey(const Key('batting_reticle_canvas')), findsNothing);

        // Toggle Assisted Fielding OFF then back ON while fielding is active.
        await tester.tap(find.byKey(const Key('assisted_fielding_toggle')));
        await tester.pump();
        expect(game.fieldingController.assistedFielding, isFalse);
        await tester.tap(find.byKey(const Key('assisted_fielding_toggle')));
        await tester.pump();
        expect(game.fieldingController.assistedFielding, isTrue);

        // 4. Advance simulation until assisted fielder scoops the grounder -> on-fielder Hold-to-Throw meter activates!
        for (var i = 0;
            i < 300 &&
                game.fieldingController.phase == FieldingPhase.trackingBall;
            i++) {
          game.update(1.0 / 60.0);
        }
        await tester.pump();

        expect(
          game.fieldingController.phase,
          equals(FieldingPhase.chargingThrow),
        );
        expect(game.fieldingController.ballHolder, isNotNull);
        expect(find.byKey(const Key('throw_target_1B')), findsOneWidget);

        // 5. Hold [1] key until on-fielder meter reaches the crisp green zone (~0.68), then release [1]!
        await tester.sendKeyDownEvent(LogicalKeyboardKey.digit1);
        await tester.pump();
        expect(game.fieldingController.isChargingThrow, isTrue);

        while (game.fieldingController.throwMeterValue < 0.67 &&
            game.fieldingController.isChargingThrow) {
          game.update(1.0 / 120.0);
        }
        await tester.sendKeyUpEvent(LogicalKeyboardKey.digit1);
        await tester.pump();

        expect(
          game.fieldingController.lastThrowQuality,
          equals(ThrowQuality.greenLaser),
        );
        expect(
          game.fieldingController.phase,
          equals(FieldingPhase.throwInFlight),
        );

        // 6. Advance throw flight to 1st base -> OUT AT 1ST!
        for (var i = 0;
            i < 240 && game.controller.phase != AtBatPhase.deadBall;
            i++) {
          game.update(1.0 / 60.0);
        }
        await tester.pump();

        expect(game.fieldingController.outcome, equals(FieldingOutcome.groundOut));
        expect(game.outs, equals(1));
        expect(find.text('OUT AT 1ST!'), findsOneWidget);
        expect(
          (tester.widget(find.byKey(const Key('count_O'))) as Text).data,
          equals('1'),
        );
      },
    );

    testWidgets(
      'selects pitch, toggles Load-and-Fire & HR Derby, power-swings for a Home Run, and updates Scorebug',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1280, 720);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final game = DiamondChaosGame(
          ballparkConfig: const BallparkConfig(
            leftFieldDistance: 330.0,
            centerFieldDistance: 405.0,
            rightFieldDistance: 325.0,
            wallHeight: 10.0,
          ),
          windupDuration: 0.30,
          autoAdvanceDelay: null,
          cpuPitchingEnabled: true,
          cpuPitchDelay: 99.0,
        );

        await tester.pumpWidget(DiamondChaosApp(game: game));
        await tester.pump(const Duration(milliseconds: 50));

        // When user is batting (CPU pitching), pitch wheel, corner swing box, and fielding are hidden.
        expect(find.byKey(const Key('pitch_icon_wheel')), findsNothing);
        expect(find.byKey(const Key('fielding_overlay_panel')), findsNothing);
        expect(find.byKey(const Key('batting_controls_panel')), findsNothing);
        expect(find.byKey(const Key('batting_reticle_canvas')), findsOneWidget);

        // Enable HR Derby and Load-and-Fire mode, verifying Scorebug updates to DERBY.
        game.setHomeRunDerby(true);
        game.setLoadAndFire(true);
        await tester.pump();
        expect(game.homeRunDerbyMode, isTrue);
        expect(game.loadAndFireEnabled, isTrue);
        expect(find.text('DERBY'), findsOneWidget);

        // Move directional aim with arrow keys, then release back to neutral.
        await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowRight);
        await tester.pump();
        expect(game.directionalAimX, greaterThan(0.0));
        await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowRight);
        await tester.pump();
        expect(game.directionalAimX, closeTo(0.0, 1e-6));
        game.moveReticleWorld(0.0, 2.5);

        // Throw Derby grooved fastball and advance through windup.
        game.startPitch(targetX: 0.0, targetZ: 2.5);
        await tester.pump();
        expect(game.isWindingUp, isTrue);
        game.update(0.31);
        await tester.pump();
        expect(game.controller.phase, equals(AtBatPhase.pitchInFlight));

        // Perform two-step Load-and-Fire with Shift key!
        final flightTime = game.controller.activePitch!.flightTime;
        game.update(flightTime - AtBatController.optimalLoadHoldSec);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await tester.pump();
        expect(game.controller.isLoaded, isTrue);
        expect(game.batterComponent.animState, equals(BatterAnimState.loading));

        game.update(AtBatController.optimalLoadHoldSec);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        await tester.pump();

        expect(game.controller.phase, equals(AtBatPhase.ballInPlay));
        expect(game.controller.lastSwing?.contactMade, isTrue);
        expect(game.controller.lastSwing!.loadBonus, greaterThan(0.8));
        expect(game.controller.lastSwing!.exitVelocityMph!, greaterThan(116.0));
        expect(game.lastTimingPopupLabel, equals('PERFECT'));
        expect(game.hitStopRemaining, closeTo(DiamondChaosGame.solidContactHitStopSec, 1e-6));
        expect(game.shakeRemaining, greaterThan(0.0));

        // Simulate flight over CF wall -> HOME RUN!
        for (var i = 0; i < 240 && !game.isHomeRun; i++) {
          game.update(1.0 / 60.0);
        }
        await tester.pump();

        expect(game.isHomeRun, isTrue);
        expect(game.homeRuns, equals(1));
        expect(find.text('HOME RUN!'), findsOneWidget);

        // Settle and tap NEXT PITCH.
        for (var i = 0; i < 240 && game.controller.phase != AtBatPhase.deadBall; i++) {
          game.update(1.0 / 60.0);
        }
        await tester.pump();
        await tester.tap(find.byKey(const Key('next_pitch_button')));
        await tester.pump();
        expect(game.controller.phase, equals(AtBatPhase.selectingPitch));
      },
    );

    testWidgets(
      'tracks strikes and outs on the Scorebug across a full 3-strike strikeout loop',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1280, 720);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final game = DiamondChaosGame(
          windupDuration: 0.0,
          autoAdvanceDelay: null,
        );

        await tester.pumpWidget(DiamondChaosApp(game: game));
        await tester.pump(const Duration(milliseconds: 50));

        for (var strikeNum = 1; strikeNum <= 3; strikeNum++) {
          game.startPitch(targetX: 0.0, targetZ: 2.5);
          await tester.pump();
          expect(game.controller.phase, equals(AtBatPhase.pitchInFlight));

          // Wildly early Space swing -> swing and miss!
          game.update(0.05);
          await tester.sendKeyEvent(LogicalKeyboardKey.space);
          await tester.pump();

          expect(game.controller.phase, equals(AtBatPhase.deadBall));
          expect(game.controller.strikes, equals(strikeNum));

          if (strikeNum < 3) {
            expect(find.text('SWING & MISS'), findsOneWidget);
            expect(
              (tester.widget(find.byKey(const Key('count_S'))) as Text).data,
              equals('$strikeNum'),
            );
            await tester.sendKeyEvent(LogicalKeyboardKey.enter);
            await tester.pump();
          } else {
            expect(find.text('STRIKEOUT!'), findsOneWidget);
            expect(game.outs, equals(1));
            expect(
              (tester.widget(find.byKey(const Key('count_O'))) as Text).data,
              equals('1'),
            );
          }
        }
      },
    );
  });
}
