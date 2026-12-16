import 'dart:ui' as ui;

import 'package:diamond_chaos/game/baseball_component.dart';
import 'package:diamond_chaos/game/batter_component.dart';
import 'package:diamond_chaos/game/diamond_chaos_game.dart';
import 'package:diamond_chaos/game/field_projection.dart';
import 'package:diamond_chaos/game/pitcher_component.dart';
import 'package:diamond_chaos/main.dart';
import 'package:diamond_chaos/sim/at_bat_controller.dart';
import 'package:diamond_chaos/sim/ballpark_config.dart';
import 'package:flame/components.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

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
  group('Game components', () {
    test('BaseballComponent scales and fades ground shadow dynamically with height z', () {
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
          position: const Vec3(2.0, 60.5, 12.0),
          velocity: const Vec3(0.0, -120.0, 2.0),
        );
      final comp = BaseballComponent(projection: proj, ball: ball);

      comp.update(1.0 / 60.0);
      _renderComponent(comp, Vector2(1280, 720));
      expect(comp.isVisible, isTrue);
    });

    test('PitcherComponent and BatterComponent animate windup and swing cleanly', () {
      final proj = FieldProjection(viewportSize: Vector2(1280, 720));
      final pitcher = PitcherComponent(projection: proj);
      final batter = BatterComponent(projection: proj);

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

      expect(batter.animState, equals(BatterAnimState.idle));
      batter.triggerSwing(powerSwing: true);
      expect(batter.animState, equals(BatterAnimState.swinging));
      expect(batter.isPowerSwing, isTrue);
      batter.update(0.10);
      _renderComponent(batter, Vector2(1280, 720));

      batter.update(0.15);
      expect(batter.animState, equals(BatterAnimState.followThrough));
      batter.update(0.50);
      expect(batter.animState, equals(BatterAnimState.idle));
    });
  });

  group('Full pitch-and-swing vertical slice integration tests', () {
    testWidgets(
      'selects pitch, moves reticle via keyboard, power-swings for a Home Run, and updates Scorebug',
      (WidgetTester tester) async {
        // Use a large enough desktop viewport so all overlays have crisp layout.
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
        );

        await tester.pumpWidget(DiamondChaosApp(game: game));
        await tester.pump(const Duration(milliseconds: 50));

        // 1. Select Curveball via UI button, then 4-Seam via keyboard shortcut [1].
        await tester.tap(find.byKey(const Key('pitch_btn_curveball')));
        await tester.pump();
        expect(game.selectedPitch, equals(PitchType.curveball));

        await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
        await tester.pump();
        expect(game.selectedPitch, equals(PitchType.fourSeamFastball));

        // 2. Move batting reticle with keyboard arrow keys, then re-center for a barrel shot.
        final initialX = game.controller.reticleX;
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pump();
        expect(game.controller.reticleX, greaterThan(initialX));

        await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
        await tester.pump();
        expect(game.controller.reticleX, closeTo(initialX, 1e-6));

        // 3. Throw pitch directly to center of strike zone (0.0, 2.5) and verify windup.
        game.startPitch(targetX: 0.0, targetZ: 2.5);
        await tester.pump();
        expect(game.isWindingUp, isTrue);
        expect(game.pitcherComponent.animState, equals(PitcherAnimState.windup));

        // Complete windup -> pitch enters flight.
        game.update(0.31);
        await tester.pump();
        expect(game.isWindingUp, isFalse);
        expect(game.controller.phase, equals(AtBatPhase.pitchInFlight));
        expect(
          game.pitcherComponent.animState,
          equals(PitcherAnimState.followThrough),
        );

        // 4. Advance pitch to exact strike-zone arrival time and tap POWER swing!
        final flightTime = game.controller.activePitch!.flightTime;
        game.update(flightTime);
        await tester.pump();

        await tester.tap(find.byKey(const Key('power_swing_button')));
        await tester.pump();

        expect(game.batterComponent.animState, equals(BatterAnimState.swinging));
        expect(game.controller.phase, equals(AtBatPhase.ballInPlay));
        expect(game.controller.lastSwing?.contactMade, isTrue);
        expect(game.controller.lastSwing?.exitVelocityMph, closeTo(112.0, 0.2));
        expect(game.controller.lastSwing?.launchAngleDeg, closeTo(24.0, 0.2));

        // Verify Exit Velocity & Launch Angle display in the Batted Ball HUD.
        expect(find.text('112.0 MPH'), findsOneWidget);
        expect(find.text('24.0°'), findsOneWidget);

        // 5. Simulate ball flight over the 405 ft center-field wall -> HOME RUN!
        for (var i = 0; i < 240 && !game.isHomeRun; i++) {
          game.update(1.0 / 60.0);
        }
        await tester.pump();

        expect(game.isHomeRun, isTrue);
        expect(game.homeRuns, equals(1));
        expect(game.runs, equals(1));
        expect(find.text('HOME RUN!'), findsOneWidget);

        // Let the home run ball finish and settle into deadBall, then tap NEXT PITCH.
        for (var i = 0; i < 240 && game.controller.phase != AtBatPhase.deadBall; i++) {
          game.update(1.0 / 60.0);
        }
        await tester.pump();
        expect(game.controller.phase, equals(AtBatPhase.deadBall));
        expect(find.byKey(const Key('next_pitch_button')), findsOneWidget);

        await tester.tap(find.byKey(const Key('next_pitch_button')));
        await tester.pump();
        expect(game.controller.phase, equals(AtBatPhase.selectingPitch));
        expect(find.text('HOME RUN!'), findsNothing);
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
          // Throw via THROW PITCH button with deterministic strike-zone target.
          game.startPitch(targetX: 0.0, targetZ: 2.5);
          await tester.pump();
          expect(game.controller.phase, equals(AtBatPhase.pitchInFlight));

          // Swing wildly early via Space keyboard shortcut -> swing and miss!
          game.update(0.05);
          await tester.sendKeyEvent(LogicalKeyboardKey.space);
          await tester.pump();

          expect(game.controller.phase, equals(AtBatPhase.deadBall));
          expect(game.controller.strikes, equals(strikeNum));

          if (strikeNum < 3) {
            expect(find.text('SWING & MISS'), findsOneWidget);
            expect(find.byKey(const Key('count_S')), findsOneWidget);
            expect(
              (tester.widget(find.byKey(const Key('count_S'))) as Text).data,
              equals('$strikeNum'),
            );
            // Advance via Enter shortcut.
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
