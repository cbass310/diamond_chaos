import 'dart:io';

import 'package:diamond_chaos/sim/at_bat_controller.dart';
import 'package:diamond_chaos/sim/fielding_controller.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Pure Dart fielding boundary', () {
    test('fielding_controller.dart has zero Flutter, Flame, or dart:ui imports', () {
      final file = File('lib/sim/fielding_controller.dart');
      expect(file.existsSync(), isTrue);
      final content = file.readAsStringSync();
      expect(content, isNot(contains('package:flutter')));
      expect(content, isNot(contains('package:flame')));
      expect(content, isNot(contains('dart:ui')));
    });
  });

  group("Hitter's Eye pitch tell & batterVision", () {
    test('maps each PitchType to its expected Hitter\'s Eye color category', () {
      expect(PitchType.fourSeamFastball.hittersEyeColor, equals(HittersEyeColor.red));
      expect(PitchType.curveball.hittersEyeColor, equals(HittersEyeColor.blue));
      expect(PitchType.slider.hittersEyeColor, equals(HittersEyeColor.yellow));
      expect(PitchType.changeup.hittersEyeColor, equals(HittersEyeColor.green));
    });

    test('higher batterVision reveals tell earlier and keeps it visible longer', () {
      final lowWindow = AtBatController.computeHittersEyeWindow(20);
      final highWindow = AtBatController.computeHittersEyeWindow(95);
      final zeroWindow = AtBatController.computeHittersEyeWindow(0);

      expect(zeroWindow.durationSec, equals(0.0));
      expect(highWindow.startSec, lessThan(lowWindow.startSec));
      expect(highWindow.durationSec, greaterThan(lowWindow.durationSec));

      // Verify live tell visibility lifecycle during pitchInFlight.
      final highVisionCtrl = AtBatController(batterVision: 95);
      final lowVisionCtrl = AtBatController(batterVision: 20);
      final zeroVisionCtrl = AtBatController(batterVision: 0);

      highVisionCtrl.throwPitch(
        pitchType: PitchType.curveball,
        targetX: 0.0,
        targetZ: 2.5,
      );
      lowVisionCtrl.throwPitch(
        pitchType: PitchType.curveball,
        targetX: 0.0,
        targetZ: 2.5,
      );
      zeroVisionCtrl.throwPitch(
        pitchType: PitchType.curveball,
        targetX: 0.0,
        targetZ: 2.5,
      );

      // Immediately at release (t = 0.01s), tell is not visible yet.
      highVisionCtrl.update(0.01);
      lowVisionCtrl.update(0.01);
      zeroVisionCtrl.update(0.01);
      expect(highVisionCtrl.hittersEye.isVisible, isFalse);
      expect(lowVisionCtrl.hittersEye.isVisible, isFalse);
      expect(zeroVisionCtrl.hittersEye.isVisible, isFalse);

      // At t = 0.07s: high vision sees blue Curveball tell, low vision does not yet.
      highVisionCtrl.update(0.06);
      lowVisionCtrl.update(0.06);
      zeroVisionCtrl.update(0.06);
      expect(highVisionCtrl.hittersEye.isVisible, isTrue);
      expect(highVisionCtrl.hittersEye.color, equals(HittersEyeColor.blue));
      expect(highVisionCtrl.hittersEye.intensity, greaterThan(0.0));
      expect(lowVisionCtrl.hittersEye.isVisible, isFalse);
      expect(zeroVisionCtrl.hittersEye.isVisible, isFalse);

      // At t = 0.16s: both high and low vision see the tell; zero vision stays hidden.
      highVisionCtrl.update(0.09);
      lowVisionCtrl.update(0.09);
      zeroVisionCtrl.update(0.09);
      expect(highVisionCtrl.hittersEye.isVisible, isTrue);
      expect(lowVisionCtrl.hittersEye.isVisible, isTrue);
      expect(lowVisionCtrl.hittersEye.color, equals(HittersEyeColor.blue));
      expect(zeroVisionCtrl.hittersEye.isVisible, isFalse);

      // At t = 0.27s: low vision tell has faded out, high vision still sees it!
      highVisionCtrl.update(0.11);
      lowVisionCtrl.update(0.11);
      expect(lowVisionCtrl.hittersEye.isVisible, isFalse);
      expect(highVisionCtrl.hittersEye.isVisible, isTrue);
    });
  });

  group('MVP Directional Hitting & Load-and-Fire', () {
    test('aimX biases spray angle left/right and aimZ biases launch angle up/down', () {
      SwingResult performSwing({double aimX = 0.0, double aimZ = 0.0}) {
        final ctrl = AtBatController();
        final sol = ctrl.throwPitch(
          pitchType: PitchType.fourSeamFastball,
          targetX: 0.0,
          targetZ: 2.5,
        );
        ctrl.setReticle(0.0, 2.5);
        ctrl.update(sol.flightTime);
        return ctrl.swing(powerSwing: false, aimX: aimX, aimZ: aimZ);
      }

      final neutral = performSwing();
      final pullLeft = performSwing(aimX: -1.0);
      final pushRight = performSwing(aimX: 1.0);
      final flyUp = performSwing(aimZ: 1.0);
      final groundDown = performSwing(aimZ: -1.0);

      expect(pullLeft.sprayAngleDeg!, lessThan(neutral.sprayAngleDeg! - 10.0));
      expect(pushRight.sprayAngleDeg!, greaterThan(neutral.sprayAngleDeg! + 10.0));
      expect(flyUp.launchAngleDeg!, greaterThan(neutral.launchAngleDeg! + 10.0));
      expect(groundDown.launchAngleDeg!, lessThan(neutral.launchAngleDeg! - 10.0));
    });

    test('two-step Load-and-Fire awards timing bonus and boosts exit velocity', () {
      final standardCtrl = AtBatController();
      final sol1 = standardCtrl.throwPitch(
        pitchType: PitchType.fourSeamFastball,
        targetX: 0.0,
        targetZ: 2.5,
      );
      standardCtrl.setReticle(0.0, 2.5);
      standardCtrl.update(sol1.flightTime);
      final standardSwing = standardCtrl.swing(powerSwing: true);

      final loadCtrl = AtBatController();
      final sol2 = loadCtrl.throwPitch(
        pitchType: PitchType.fourSeamFastball,
        targetX: 0.0,
        targetZ: 2.5,
      );
      loadCtrl.setReticle(0.0, 2.5);

      // Start loading ~0.22s before plate arrival (optimal load hold window).
      final preLoadTime = sol2.flightTime - AtBatController.optimalLoadHoldSec;
      loadCtrl.update(preLoadTime);
      loadCtrl.startLoad();
      expect(loadCtrl.isLoaded, isTrue);

      loadCtrl.update(AtBatController.optimalLoadHoldSec);
      final loadedSwing = loadCtrl.swing(powerSwing: true, useLoadAndFire: true);

      expect(loadCtrl.isLoaded, isFalse);
      expect(loadedSwing.loadBonus, closeTo(1.0, 0.05));
      expect(
        loadedSwing.exitVelocityMph!,
        greaterThan(standardSwing.exitVelocityMph! + 5.0),
      );
    });
  });

  group('FieldingController — 7 positions, assisted fielding, and Hold-to-Throw meter', () {
    test('initializes all 7 standard defensive positions in 3D world feet', () {
      final fielding = FieldingController();
      expect(fielding.fielders, hasLength(7));
      expect(
        fielding.fielders.map((f) => f.position.label).toSet(),
        equals({'1B', '2B', 'SS', '3B', 'LF', 'CF', 'RF'}),
      );

      for (final f in fielding.fielders) {
        expect(f.currentPosition.y, greaterThan(60.0));
        expect(f.currentPosition.z, equals(0.0));
      }
    });

    test('assistedFielding auto-routes nearest fielder to intercept grounder; disabled leaves fielders stationary', () {
      // 1. Assisted fielding ON: sharp grounder toward SS (-24, 118).
      final ballAssisted = BallPhysics()
        ..launch(
          position: const Vec3(0.0, 0.0, 2.0),
          velocity: const Vec3(-22.0, 105.0, -10.0),
        );
      final assistedCtrl = FieldingController(assistedFielding: true);
      assistedCtrl.startPlay(ballAssisted);

      for (var i = 0; i < 240 && assistedCtrl.phase == FieldingPhase.trackingBall; i++) {
        ballAssisted.step(1.0 / 60.0);
        assistedCtrl.update(1.0 / 60.0, ballAssisted);
      }

      expect(assistedCtrl.phase, equals(FieldingPhase.chargingThrow));
      expect(assistedCtrl.ballHolder, equals(FielderPosition.shortstop));
      expect(
        assistedCtrl.fielderAt(FielderPosition.shortstop).actionState,
        equals(FielderActionState.holdingBall),
      );

      // 2. Assisted fielding OFF: same grounder passes by SS without auto-pursuit.
      final ballManual = BallPhysics()
        ..launch(
          position: const Vec3(0.0, 0.0, 2.0),
          velocity: const Vec3(-10.0, 115.0, -10.0),
        );
      final manualCtrl = FieldingController(assistedFielding: false);
      manualCtrl.startPlay(ballManual);
      final ssStart = manualCtrl.fielderAt(FielderPosition.shortstop).currentPosition;

      for (var i = 0; i < 90; i++) {
        ballManual.step(1.0 / 60.0);
        manualCtrl.update(1.0 / 60.0, ballManual);
      }

      expect(
        manualCtrl.fielderAt(FielderPosition.shortstop).currentPosition,
        equals(ssStart),
      );
    });

    test('assistedFielding catches high fly ball on the fly for a Fly Out', () {
      final ball = BallPhysics()
        ..launch(
          position: const Vec3(0.0, 0.0, 2.5),
          velocity: const Vec3(5.0, 92.0, 52.0),
        );
      final fielding = FieldingController(assistedFielding: true);
      fielding.startPlay(ball);

      for (var i = 0; i < 300 && fielding.phase == FieldingPhase.trackingBall; i++) {
        ball.step(1.0 / 60.0);
        fielding.update(1.0 / 60.0, ball);
      }

      expect(fielding.phase, equals(FieldingPhase.playResolved));
      expect(fielding.outcome, equals(FieldingOutcome.flyOut));
      expect(fielding.ballHolder, equals(FielderPosition.centerField));
    });

    test('Hold-to-Throw meter resolves greenLaser -> Out, underthrow -> Safe/BaseHit, overthrow -> OverthrowError', () {
      FieldingOutcome runThrowScenario(double targetMeter) {
        final ball = BallPhysics()
          ..launch(
            position: const Vec3(0.0, 0.0, 2.0),
            velocity: const Vec3(-25.0, 108.0, -14.0),
          );
        final fielding = FieldingController(assistedFielding: true);
        fielding.startPlay(ball);

        // Field the grounder at SS.
        for (var i = 0; i < 240 && fielding.phase == FieldingPhase.trackingBall; i++) {
          ball.step(1.0 / 60.0);
          fielding.update(1.0 / 60.0, ball);
        }
        expect(fielding.phase, equals(FieldingPhase.chargingThrow));

        // Charge throw meter until reaching targetMeter, then release.
        fielding.beginThrowCharge();
        while (fielding.isChargingThrow && fielding.throwMeterValue < targetMeter) {
          fielding.update(1.0 / 120.0, ball);
        }
        if (fielding.phase == FieldingPhase.chargingThrow) {
          fielding.releaseThrow(ball);
        }

        expect(fielding.phase, equals(FieldingPhase.throwInFlight));

        // Advance throw flight to resolution.
        for (var i = 0; i < 300 && fielding.phase == FieldingPhase.throwInFlight; i++) {
          fielding.update(1.0 / 60.0, ball);
        }

        expect(fielding.phase, equals(FieldingPhase.playResolved));
        return fielding.outcome;
      }

      // 1. Crisp green-zone laser (~0.68) beats runner to 1st base -> Ground Out!
      expect(runThrowScenario(0.68), equals(FieldingOutcome.groundOut));

      // 2. Weak early underthrow (~0.25) arrives after runner reaches 1B -> Base Hit!
      expect(runThrowScenario(0.25), equals(FieldingOutcome.baseHit));

      // 3. Red-zone overthrow (~0.92) sails past 1B -> Overthrow Error!
      expect(runThrowScenario(0.92), equals(FieldingOutcome.overthrowError));
    });
  });
}
