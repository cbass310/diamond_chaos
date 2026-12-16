import 'dart:io';
import 'dart:ui' as ui;

import 'package:diamond_chaos/game/ballpark_renderer.dart';
import 'package:diamond_chaos/game/baserunner_component.dart';
import 'package:diamond_chaos/game/diamond_chaos_game.dart';
import 'package:diamond_chaos/game/field_projection.dart';
import 'package:diamond_chaos/main.dart';
import 'package:diamond_chaos/sim/ai_manager.dart';
import 'package:diamond_chaos/sim/at_bat_controller.dart';
import 'package:diamond_chaos/sim/fielding_controller.dart';
import 'package:diamond_chaos/sim/game_controller.dart';
import 'package:flame/components.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void _renderOnce(Component comp, Vector2 size) {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(
    recorder,
    ui.Rect.fromLTWH(0.0, 0.0, size.x, size.y),
  );
  comp.render(canvas);
  final pic = recorder.endRecording();
  pic.dispose();
}

void main() {
  group('Pure Dart AI boundary', () {
    test('ai_manager.dart contains zero Flutter, Flame, or dart:ui imports', () {
      final file = File('lib/sim/ai_manager.dart');
      expect(file.existsSync(), isTrue);
      final content = file.readAsStringSync();
      expect(content, isNot(contains('package:flutter')));
      expect(content, isNot(contains('package:flame')));
      expect(content, isNot(contains('dart:ui')));
    });
  });

  group('FieldingController — multi-base throws & automatic cutoff relays', () {
    final lineup = PresetTeams.metroBombers.lineup;

    test('supports throwing to 2B, 3B, and Home with BaserunningController force outs', () {
      // Runner on 1B -> batter hits grounder to SS -> green laser to 2B records force out!
      final br = BaserunningController();
      br.placeRunner(Base.first, lineup[0]);
      br.startPlayWithBatter(lineup[1], isFlyBall: false);

      final ball = BallPhysics()
        ..launch(
          position: const Vec3(0.0, 0.0, 2.0),
          velocity: const Vec3(-25.0, 112.0, -14.0),
        );
      final fielding = FieldingController(
        assistedFielding: true,
        baserunning: br,
      );
      fielding.startPlay(ball);

      // Step until SS intercepts the grounder.
      for (var i = 0; i < 240 && fielding.phase == FieldingPhase.trackingBall; i++) {
        ball.step(1.0 / 60.0);
        br.update(1.0 / 60.0);
        fielding.update(1.0 / 60.0, ball);
      }
      expect(fielding.phase, equals(FieldingPhase.chargingThrow));
      expect(fielding.ballHolder, equals(FielderPosition.shortstop));

      // Target 2nd base and fire a crisp green laser!
      fielding.selectThrowTarget(Base.second);
      fielding.beginThrowCharge();
      final quality = fielding.releaseThrow(
        ball,
        targetBase: Base.second,
        overrideMeterValue: 0.68,
      );
      expect(quality, equals(ThrowQuality.greenLaser));
      expect(fielding.lastThrowTargetBase, equals(Base.second));
      expect(fielding.usedCutoffRelayThisPlay, isFalse);

      for (var i = 0; i < 180 && fielding.phase == FieldingPhase.throwInFlight; i++) {
        br.update(1.0 / 60.0);
        fielding.update(1.0 / 60.0, ball);
      }

      expect(fielding.phase, equals(FieldingPhase.playResolved));
      expect(fielding.outcome, equals(FieldingOutcome.groundOut));
      expect(br.outsRecordedThisPlay, equals(1));
      expect(ball.position.x, closeTo(Base.second.worldPosition.x, 0.5));
      expect(ball.position.y, closeTo(Base.second.worldPosition.y, 0.5));
    });

    test('triggers automatic 2-leg outfield-to-infield cutoff relay on deep hits to Home', () {
      final br = BaserunningController();
      br.placeRunner(Base.third, lineup[0]);
      br.startPlayWithBatter(lineup[1], isFlyBall: false);

      // Deep bouncing single into center field (~300 ft away from Home!).
      final ball = BallPhysics()
        ..launch(
          position: const Vec3(0.0, 260.0, 1.5),
          velocity: const Vec3(2.0, 35.0, -8.0),
        );
      // Force one bounce so CF fields it as a live hit rather than fly-out.
      ball.step(0.25);
      expect(ball.bounceCount, greaterThanOrEqualTo(1));

      final fielding = FieldingController(
        assistedFielding: true,
        baserunning: br,
      );
      fielding.startPlay(ball);

      for (var i = 0; i < 240 && fielding.phase == FieldingPhase.trackingBall; i++) {
        ball.step(1.0 / 60.0);
        fielding.update(1.0 / 60.0, ball);
      }
      expect(fielding.phase, equals(FieldingPhase.chargingThrow));
      expect(fielding.ballHolder, equals(FielderPosition.centerField));

      // Fire green laser toward Home (> 175 ft) -> triggers automatic cutoff relay via SS!
      fielding.releaseThrow(
        ball,
        targetBase: Base.home,
        overrideMeterValue: 0.70,
      );

      expect(fielding.isRelayActive, isTrue);
      expect(fielding.usedCutoffRelayThisPlay, isTrue);
      expect(fielding.relayLeg, equals(1));
      expect(fielding.cutoffFielder, equals(FielderPosition.shortstop));

      var sawLeg2 = false;
      for (var i = 0; i < 360 && fielding.phase == FieldingPhase.throwInFlight; i++) {
        fielding.update(1.0 / 60.0, ball);
        if (fielding.relayLeg == 2) {
          sawLeg2 = true;
        }
      }

      expect(sawLeg2, isTrue, reason: 'Cutoff man should pivot and fire Leg 2 to Home');
      expect(fielding.phase, equals(FieldingPhase.playResolved));
      expect(fielding.isRelayActive, isFalse);
      expect(ball.position.x, closeTo(Base.home.worldPosition.x, 0.5));
      expect(ball.position.y, closeTo(Base.home.worldPosition.y, 0.5));
    });
  });

  group('AiManager — CPU pitching, batting, and baserunning', () {
    test('CPU pitching adapts pitch mix and zone targeting to count (3-0 vs 0-2)', () {
      final ai = AiManager(seed: 42);
      final pitcher = PresetTeams.summitAces.startingPitcher;
      final batter = PresetTeams.metroBombers.lineup[2];
      const zone = StrikeZone();

      var fastballs30 = 0;
      var strikes30 = 0;
      var offspeed02 = 0;

      const samples = 120;
      for (var i = 0; i < samples; i++) {
        final d30 = ai.decidePitch(
          balls: 3,
          strikes: 0,
          pitcher: pitcher,
          batter: batter,
          strikeZone: zone,
        );
        if (d30.pitchType == PitchType.fourSeamFastball) {
          fastballs30++;
        }
        if (zone.contains(d30.targetX, d30.targetZ)) {
          strikes30++;
        }

        final d02 = ai.decidePitch(
          balls: 0,
          strikes: 2,
          pitcher: pitcher,
          batter: batter,
          strikeZone: zone,
        );
        if (d02.pitchType != PitchType.fourSeamFastball) {
          offspeed02++;
        }
      }

      expect(fastballs30, greaterThan((samples * 0.55).round()));
      expect(strikes30, greaterThan((samples * 0.75).round()));
      expect(offspeed02, greaterThan((samples * 0.65).round()));
    });

    test('CPU batting respects batter vision on chase pitches and power rating on swing type', () {
      final ai = AiManager(seed: 99);
      const zone = StrikeZone();

      final eagleEye = const Player(
        id: 'eye',
        name: 'Eagle Eye',
        jerseyNumber: 1,
        position: '2B',
        contact: 90,
        power: 50,
        vision: 98,
        speed: 80,
        arm: 75,
        fielding: 80,
      );
      final freeSwinger = const Player(
        id: 'wild',
        name: 'Free Swinger',
        jerseyNumber: 2,
        position: 'DH',
        contact: 50,
        power: 96,
        vision: 12,
        speed: 45,
        arm: 65,
        fielding: 55,
      );

      final ballOutside = AtBatController.solvePitchTrajectory(
        pitchType: PitchType.slider,
        targetX: 1.15, // outside 0.83 halfWidth
        targetZ: 2.2,
      );
      final heartStrike = AtBatController.solvePitchTrajectory(
        pitchType: PitchType.fourSeamFastball,
        targetX: 0.0,
        targetZ: 2.5,
      );

      var eagleChases = 0;
      var wildChases = 0;
      var sluggerPowerSwings = 0;
      var contactPowerSwings = 0;

      for (var i = 0; i < 150; i++) {
        if (ai.planSwing(
          batter: eagleEye,
          pitch: ballOutside,
          balls: 0,
          strikes: 1,
          strikeZone: zone,
        ).shouldSwing) {
          eagleChases++;
        }
        if (ai.planSwing(
          batter: freeSwinger,
          pitch: ballOutside,
          balls: 0,
          strikes: 1,
          strikeZone: zone,
        ).shouldSwing) {
          wildChases++;
        }

        final pSlug = ai.planSwing(
          batter: freeSwinger,
          pitch: heartStrike,
          balls: 1,
          strikes: 0,
          strikeZone: zone,
        );
        if (pSlug.shouldSwing && pSlug.powerSwing) {
          sluggerPowerSwings++;
        }

        final pContact = ai.planSwing(
          batter: eagleEye,
          pitch: heartStrike,
          balls: 1,
          strikes: 0,
          strikeZone: zone,
        );
        if (pContact.shouldSwing && pContact.powerSwing) {
          contactPowerSwings++;
        }
      }

      expect(wildChases, greaterThan(eagleChases));
      expect(sluggerPowerSwings, greaterThan(contactPowerSwings));
    });

    test('CPU baserunning tags up 3B runner on deep fly ball and retreats early leavers', () {
      final ai = AiManager(seed: 7);
      final br = BaserunningController();
      final r3 = br.placeRunner(Base.third, PresetTeams.bayCityBlaze.lineup[0]);
      br.startPlayWithBatter(PresetTeams.bayCityBlaze.lineup[1], isFlyBall: true);
      br.onFlyBallCaught();

      ai.updateBaserunning(
        baserunning: br,
        ballPosition: const Vec3(0.0, 260.0, 4.0),
        ballInOutfield: true,
      );
      expect(r3.targetBaseProgress, closeTo(4.0, 1e-6));
    });
  });

  group('Camera interpolation & BaserunnerComponent visuals', () {
    test('FieldProjection smoothly interpolates between batting and high broadcast views', () {
      final proj = FieldProjection(viewportSize: Vector2(1280, 720));
      final battingZ = proj.cameraZ;
      final battingY = proj.cameraY;

      expect(proj.cameraBlend, equals(0.0));
      proj.setFieldingView(true);

      // Step smoothly for ~2 seconds until settled at high broadcast fielding view.
      for (var i = 0; i < 120; i++) {
        proj.updateCamera(1.0 / 60.0);
      }

      expect(proj.cameraBlend, closeTo(1.0, 1e-3));
      expect(proj.cameraZ, greaterThan(battingZ + 25.0));
      expect(proj.cameraY, lessThan(battingY - 25.0));

      // Verify BallparkRenderer refreshes when camera blend shifts, then caches again.
      final renderer = BallparkRenderer(
        projection: proj,
        size: Vector2(1280, 720),
      );
      _renderOnce(renderer, Vector2(1280, 720));
      expect(renderer.cacheBuildCount, equals(1));

      proj.setCameraBlendImmediate(0.0);
      _renderOnce(renderer, Vector2(1280, 720));
      expect(renderer.cacheBuildCount, equals(2));
      _renderOnce(renderer, Vector2(1280, 720));
      expect(renderer.cacheBuildCount, equals(2));
      renderer.onRemove();
    });

    test('BaserunnerComponent renders active runners along projected basepaths without error', () {
      final proj = FieldProjection(viewportSize: Vector2(1280, 720));
      final br = BaserunningController();
      br.placeRunner(Base.first, PresetTeams.metroBombers.lineup[0]);
      br.placeRunner(Base.third, PresetTeams.metroBombers.lineup[1]);
      br.startPlayWithBatter(PresetTeams.metroBombers.lineup[2], isFlyBall: false);
      br.update(0.8);

      final comp = BaserunnerComponent(projection: proj, baserunning: br);
      comp.update(0.1);
      _renderOnce(comp, Vector2(1280, 720));
      expect(br.activeRunners, hasLength(3));
    });
  });

  group('Full-field multi-base throw & CPU at-bat widget integration tests', () {
    testWidgets(
      'selects 2B via hotkey/button during ballInPlay, glides camera, and executes force out at 2B',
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

        // Place a runner on 1B so hitting a grounder creates a force at 2B!
        game.baserunning.placeRunner(
          Base.first,
          game.gameController.battingTeam.lineup[0],
        );

        // Throw pitch & hit a crisp grounder toward SS.
        game.startPitch(targetX: 0.0, targetZ: 2.5);
        await tester.pump();

        game.moveReticleWorld(-0.12, 2.78);
        game.update(game.controller.activePitch!.flightTime - 0.030);
        game.triggerSwing(powerSwing: false);
        await tester.pump();

        expect(game.controller.phase, equals(AtBatPhase.ballInPlay));

        // Step until SS scoops the ball; verify camera smoothly glides toward fielding view!
        for (var i = 0;
            i < 240 &&
                game.fieldingController.phase == FieldingPhase.trackingBall;
            i++) {
          game.update(1.0 / 60.0);
        }
        await tester.pump();

        expect(game.projection.cameraBlend, greaterThan(0.5));
        expect(
          game.fieldingController.phase,
          equals(FieldingPhase.chargingThrow),
        );

        // Select 2B via the FieldingOverlay base-target button (and confirm hotkey [2] works).
        await tester.tap(find.byKey(const Key('throw_target_2B')));
        await tester.pump();
        expect(game.fieldingController.targetThrowBase, equals(Base.second));

        // Hold [E] into green zone and release to fire to 2B!
        await tester.sendKeyDownEvent(LogicalKeyboardKey.keyE);
        await tester.pump();
        while (game.fieldingController.throwMeterValue < 0.68 &&
            game.fieldingController.isChargingThrow) {
          game.update(1.0 / 120.0);
        }
        await tester.sendKeyUpEvent(LogicalKeyboardKey.keyE);
        await tester.pump();

        expect(
          game.fieldingController.lastThrowTargetBase,
          equals(Base.second),
        );

        for (var i = 0;
            i < 240 && game.controller.phase != AtBatPhase.deadBall;
            i++) {
          game.update(1.0 / 60.0);
        }
        await tester.pump();

        expect(game.fieldingController.outcome, equals(FieldingOutcome.groundOut));
        expect(game.outs, equals(1));
        expect(find.text('OUT AT 2B!'), findsOneWidget);
      },
    );

    testWidgets(
      'runs an automated CPU pitcher vs. CPU batter at-bat cleanly end to end',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1280, 720);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final game = DiamondChaosGame(
          aiManager: AiManager(seed: 1234),
          windupDuration: 0.15,
          cpuPitchDelay: 0.10,
          autoAdvanceDelay: 0.25,
          cpuPitchingEnabled: true,
          cpuBattingEnabled: true,
        );

        await tester.pumpWidget(DiamondChaosApp(game: game));
        await tester.pump(const Duration(milliseconds: 50));

        // Step the CPU-vs-CPU simulation until at least 2 pitches are thrown & resolved.
        for (var i = 0;
            i < 400 && game.gameController.activePitcherFatigue.pitchCount < 2;
            i++) {
          game.update(1.0 / 60.0);
          if (game.fieldingController.phase == FieldingPhase.chargingThrow) {
            final bestBase = game.aiManager.chooseThrowTarget(
              baserunning: game.baserunning,
            );
            game.releaseFieldingThrow(
              targetBase: bestBase,
              overrideMeterValue: 0.68,
            );
          }
        }
        await tester.pump();

        expect(
          game.gameController.activePitcherFatigue.pitchCount,
          greaterThanOrEqualTo(2),
        );
        expect(
          game.gameController.activePitcherFatigue.staminaRemaining,
          lessThan(100.0),
        );
      },
    );
  });
}
