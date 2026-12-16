import 'dart:io';

import 'package:diamond_chaos/sim/at_bat_controller.dart';
import 'package:flutter_test/flutter_test.dart';

/// Advances [controller] in fixed [stepDt] increments until exactly [totalTime]
/// seconds have elapsed.
void advanceController(
  AtBatController controller,
  double totalTime, {
  double stepDt = 1.0 / 120.0,
}) {
  var remaining = totalTime;
  while (remaining > 1e-9) {
    final dt = remaining < stepDt ? remaining : stepDt;
    controller.update(dt);
    remaining -= dt;
  }
}

void main() {
  group('Pure Dart simulation boundary', () {
    test('lib/sim/ contains zero Flutter, Flame, or dart:ui imports', () {
      final simDir = Directory('lib/sim');
      expect(simDir.existsSync(), isTrue);

      final dartFiles = simDir
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))
          .toList();

      expect(dartFiles, isNotEmpty);

      for (final file in dartFiles) {
        final content = file.readAsStringSync();
        expect(
          content,
          isNot(contains('package:flutter')),
          reason: '${file.path} must not import Flutter',
        );
        expect(
          content,
          isNot(contains('package:flame')),
          reason: '${file.path} must not import Flame',
        );
        expect(
          content,
          isNot(contains('dart:ui')),
          reason: '${file.path} must not import dart:ui',
        );
      }
    });
  });

  group('PitchType', () {
    test('defines all four pitch types with realistic speeds and 3D Magnus break', () {
      expect(PitchType.values, hasLength(4));
      expect(
        PitchType.values,
        containsAll([
          PitchType.fourSeamFastball,
          PitchType.curveball,
          PitchType.slider,
          PitchType.changeup,
        ]),
      );

      // Speeds and MPH -> ft/s conversion.
      for (final pitch in PitchType.values) {
        expect(pitch.speedMph, greaterThan(70.0));
        expect(pitch.speedMph, lessThan(105.0));
        expect(pitch.speedFps, closeTo(pitch.speedMph * 5280.0 / 3600.0, 1e-9));
      }

      expect(
        PitchType.fourSeamFastball.speedMph,
        greaterThan(PitchType.slider.speedMph),
      );
      expect(
        PitchType.slider.speedMph,
        greaterThan(PitchType.curveball.speedMph),
      );

      // Characteristic Magnus break directions.
      expect(PitchType.fourSeamFastball.magnusAcceleration.z, greaterThan(0.0));
      expect(PitchType.curveball.magnusAcceleration.z, lessThan(0.0));
      expect(PitchType.slider.magnusAcceleration.x, lessThan(0.0));
      expect(PitchType.changeup.magnusAcceleration.x, greaterThan(0.0));
    });
  });

  group('BallPhysics', () {
    test('gravity accelerates ball at -32.174 ft/s² identically across time steps', () {
      final coarse = BallPhysics();
      final fine = BallPhysics();

      const startPos = Vec3(0.0, 60.5, 6.0);
      const startVel = Vec3(5.0, -120.0, 4.0);
      const totalT = 0.4;

      coarse.launch(position: startPos, velocity: startVel);
      fine.launch(position: startPos, velocity: startVel);

      coarse.step(totalT);
      for (var i = 0; i < 400; i++) {
        fine.step(totalT / 400.0);
      }

      const expectedZ = 6.0 + 4.0 * totalT + 0.5 * BallPhysics.gravity * totalT * totalT;
      const expectedVz = 4.0 + BallPhysics.gravity * totalT;

      expect(coarse.position.z, closeTo(expectedZ, 1e-9));
      expect(coarse.velocity.z, closeTo(expectedVz, 1e-9));

      expect(fine.position.x, closeTo(coarse.position.x, 1e-9));
      expect(fine.position.y, closeTo(coarse.position.y, 1e-9));
      expect(fine.position.z, closeTo(coarse.position.z, 1e-9));
      expect(fine.velocity.z, closeTo(coarse.velocity.z, 1e-9));
    });

    test('applies 3D Magnus spin break acceleration during airborne flight', () {
      final ball = BallPhysics();
      const spin = Vec3(-15.0, 0.0, -4.0);
      ball.launch(
        position: const Vec3(0.0, 60.5, 6.0),
        velocity: const Vec3(0.0, -120.0, 8.0),
        spinAcceleration: spin,
      );

      const t = 0.4;
      ball.step(t);

      expect(ball.position.x, closeTo(0.5 * spin.x * t * t, 1e-9));
      expect(
        ball.position.z,
        closeTo(6.0 + 8.0 * t + 0.5 * (BallPhysics.gravity + spin.z) * t * t, 1e-9),
      );
      expect(ball.velocity.x, closeTo(spin.x * t, 1e-9));
    });

    test('bounces off ground (z = 0), damps velocity, clears spin, and rolls to rest', () {
      final ball = BallPhysics(
        restitution: 0.55,
        bounceHorizontalRetention: 0.8,
      );
      ball.launch(
        position: const Vec3(0.0, 0.0, 10.0),
        velocity: const Vec3(20.0, 40.0, 0.0),
        spinAcceleration: const Vec3(-10.0, 0.0, 5.0),
      );

      // Step in 60 Hz increments until first bounce occurs.
      var elapsed = 0.0;
      while (ball.bounceCount == 0 && elapsed < 2.0) {
        ball.step(1.0 / 60.0);
        elapsed += 1.0 / 60.0;
        expect(ball.position.z, greaterThanOrEqualTo(0.0));
      }

      expect(ball.bounceCount, equals(1));
      expect(ball.velocity.z, greaterThan(0.0));
      expect(ball.spinAcceleration, equals(Vec3.zero));
      // Pre-bounce x-velocity was reduced by -10 ft/s² spin before 0.8x retention.
      expect(ball.velocity.x, lessThan(20.0 * 0.8));
      expect(ball.velocity.x, greaterThan(0.0));
      expect(ball.velocity.y, closeTo(40.0 * 0.8, 1e-6));

      // Keep stepping until ball settles and stops rolling.
      for (var i = 0; i < 600; i++) {
        ball.step(1.0 / 60.0);
        expect(ball.position.z, greaterThanOrEqualTo(0.0));
      }

      expect(ball.bounceCount, greaterThan(1));
      expect(ball.isRolling, isTrue);
      expect(ball.isAtRest, isTrue);
      expect(ball.position.z, equals(0.0));
      expect(ball.velocity, equals(Vec3.zero));
    });

    test('rejects negative time steps', () {
      final ball = BallPhysics();
      expect(() => ball.step(-0.01), throwsArgumentError);
    });
  });

  group('AtBatController — strike-zone arrival', () {
    final targets = <(String, double, double)>[
      ('center', 0.0, 2.5),
      ('high-inside', -0.65, 3.25),
      ('low-outside', 0.70, 1.65),
      ('outside ball', 1.40, 2.40),
    ];

    for (final pitchType in PitchType.values) {
      for (final (label, targetX, targetZ) in targets) {
        test(
          '${pitchType.displayName} arrives accurately at $label ($targetX, 0, $targetZ)',
          () {
            final controller = AtBatController();
            final solution = controller.throwPitch(
              pitchType: pitchType,
              targetX: targetX,
              targetZ: targetZ,
            );

            expect(controller.phase, equals(AtBatPhase.pitchInFlight));
            expect(
              solution.initialVelocity.length,
              closeTo(pitchType.speedFps, 1e-6),
            );

            // Simulate to exact plate-crossing time in 120 Hz steps.
            advanceController(controller, solution.flightTime);

            expect(controller.phase, equals(AtBatPhase.pitchInFlight));
            expect(controller.ball.position.x, closeTo(targetX, 1e-6));
            expect(controller.ball.position.y, closeTo(0.0, 1e-6));
            expect(controller.ball.position.z, closeTo(targetZ, 1e-6));
          },
        );
      }
    }

    test('breaking pitches visibly curve mid-flight before hitting target', () {
      final controller = AtBatController();
      const targetX = 0.0;
      const targetZ = 2.0;

      final solution = controller.throwPitch(
        pitchType: PitchType.curveball,
        targetX: targetX,
        targetZ: targetZ,
      );

      // At half flight time, a curveball must be noticeably off the straight line
      // connecting releasePosition and targetPosition due to gravity + Magnus break.
      final halfT = solution.flightTime * 0.5;
      advanceController(controller, halfT);

      final midpointStraight =
          (solution.releasePosition + solution.targetPosition) * 0.5;
      final midPos = controller.ball.position;

      // Downward acceleration (gravity + negative Magnus z) requires arcing above
      // the straight-line midpoint; negative Magnus x requires curving right (+x)
      // initially before breaking back left (-x).
      expect(midPos.z, greaterThan(midpointStraight.z + 1.0));
      expect(midPos.x, greaterThan(midpointStraight.x + 0.1));

      // Complete the second half of flight: lands squarely on target.
      advanceController(controller, solution.flightTime - halfT);
      expect(controller.ball.position.x, closeTo(targetX, 1e-6));
      expect(controller.ball.position.y, closeTo(0.0, 1e-6));
      expect(controller.ball.position.z, closeTo(targetZ, 1e-6));
    });
  });

  group('AtBatController — phases and ball/strike count', () {
    test('tracks called strikes up to strikeout and resets on next at-bat', () {
      final controller = AtBatController();

      for (var expectedStrikes = 1; expectedStrikes <= 3; expectedStrikes++) {
        expect(controller.phase, equals(AtBatPhase.selectingPitch));
        final sol = controller.throwPitch(
          pitchType: PitchType.fourSeamFastball,
          targetX: 0.0,
          targetZ: 2.5,
        );
        advanceController(
          controller,
          sol.flightTime + AtBatController.catcherCatchDelay + 0.05,
        );

        expect(controller.phase, equals(AtBatPhase.deadBall));
        expect(controller.lastEvent, equals(PitchEvent.calledStrike));
        expect(controller.strikes, equals(expectedStrikes));
        expect(controller.balls, equals(0));

        if (expectedStrikes < 3) {
          expect(controller.outcome, equals(AtBatOutcome.inProgress));
          controller.prepareNextPitch();
        } else {
          expect(controller.outcome, equals(AtBatOutcome.strikeout));
        }
      }

      // Next pitch after strikeout starts a clean 0-0 count.
      controller.prepareNextPitch();
      expect(controller.phase, equals(AtBatPhase.selectingPitch));
      expect(controller.balls, equals(0));
      expect(controller.strikes, equals(0));
      expect(controller.outcome, equals(AtBatOutcome.inProgress));
    });

    test('tracks called balls up to a 4-ball walk', () {
      final controller = AtBatController();

      for (var expectedBalls = 1; expectedBalls <= 4; expectedBalls++) {
        final sol = controller.throwPitch(
          pitchType: PitchType.slider,
          targetX: 1.5, // well outside strikeZone.halfWidth (0.83)
          targetZ: 2.5,
        );
        advanceController(
          controller,
          sol.flightTime + AtBatController.catcherCatchDelay + 0.05,
        );

        expect(controller.phase, equals(AtBatPhase.deadBall));
        expect(controller.lastEvent, equals(PitchEvent.calledBall));
        expect(controller.balls, equals(expectedBalls));

        if (expectedBalls < 4) {
          expect(controller.outcome, equals(AtBatOutcome.inProgress));
          controller.prepareNextPitch();
        } else {
          expect(controller.outcome, equals(AtBatOutcome.walk));
        }
      }
    });

    test('foul balls increment strikes up to 2 but never cause strikeout', () {
      final controller = AtBatController();

      for (var i = 0; i < 4; i++) {
        final sol = controller.throwPitch(
          pitchType: PitchType.fourSeamFastball,
          targetX: 0.0,
          targetZ: 2.5,
        );
        controller.setReticle(0.0, 2.5);

        // Very early swing still inside normalTimingWindow (0.12s), yielding
        // sprayAngleDeg = -(0.105 / 0.12) * 58 = -50.75° -> foul ball.
        advanceController(controller, sol.flightTime - 0.105);
        final swing = controller.swing(powerSwing: false);

        expect(swing.contactMade, isTrue);
        expect(swing.isFoul, isTrue);
        expect(controller.phase, equals(AtBatPhase.deadBall));
        expect(controller.lastEvent, equals(PitchEvent.foulBall));
        expect(controller.strikes, equals(i < 2 ? i + 1 : 2));
        expect(controller.outcome, equals(AtBatOutcome.inProgress));

        controller.prepareNextPitch();
      }
    });

    test('fair contact enters ballInPlay and transitions to deadBall when at rest', () {
      final controller = AtBatController();
      final sol = controller.throwPitch(
        pitchType: PitchType.changeup,
        targetX: 0.0,
        targetZ: 2.5,
      );
      controller.setReticle(0.0, 2.5);
      advanceController(controller, sol.flightTime);

      final result = controller.swing(powerSwing: false);
      expect(result.contactMade, isTrue);
      expect(result.isFoul, isFalse);
      expect(controller.phase, equals(AtBatPhase.ballInPlay));
      expect(controller.outcome, equals(AtBatOutcome.ballInPlay));

      // Simulate batted ball flight, bounce, roll, and settle.
      advanceController(controller, 15.0, stepDt: 1.0 / 60.0);
      expect(controller.phase, equals(AtBatPhase.deadBall));
    });

    test('throws StateError for invalid phase actions', () {
      final controller = AtBatController();
      expect(() => controller.swing(powerSwing: false), throwsStateError);
      expect(() => controller.prepareNextPitch(), throwsStateError);

      controller.throwPitch(
        pitchType: PitchType.fourSeamFastball,
        targetX: 0.0,
        targetZ: 2.5,
      );
      expect(
        () => controller.throwPitch(
          pitchType: PitchType.slider,
          targetX: 0.0,
          targetZ: 2.5,
        ),
        throwsStateError,
      );
    });
  });

  group('AtBatController — swing-and-miss bounds and contact quality', () {
    test('early swing outside timing window is a swing-and-miss', () {
      final controller = AtBatController();
      final sol = controller.throwPitch(
        pitchType: PitchType.fourSeamFastball,
        targetX: 0.0,
        targetZ: 2.5,
      );
      controller.setReticle(0.0, 2.5);

      // Swing 0.15s early (> normalTimingWindow of 0.12s).
      advanceController(controller, sol.flightTime - 0.15);
      final result = controller.swing(powerSwing: false);

      expect(result.contactMade, isFalse);
      expect(result.timingError, closeTo(-0.15, 1e-6));
      expect(result.contactQuality, equals(0.0));
      expect(result.sprayAngleDeg, isNull);
      expect(result.launchAngleDeg, isNull);
      expect(controller.strikes, equals(1));
      expect(controller.lastEvent, equals(PitchEvent.swingingStrike));
      expect(controller.phase, equals(AtBatPhase.deadBall));
    });

    test('late swing outside timing window is a swing-and-miss', () {
      final controller = AtBatController();
      final sol = controller.throwPitch(
        pitchType: PitchType.fourSeamFastball,
        targetX: 0.0,
        targetZ: 2.5,
      );
      controller.setReticle(0.0, 2.5);

      // Swing 0.15s late (> normalTimingWindow 0.12s, < catcherCatchDelay 0.20s).
      advanceController(controller, sol.flightTime + 0.15);
      final result = controller.swing(powerSwing: false);

      expect(result.contactMade, isFalse);
      expect(result.timingError, closeTo(0.15, 1e-6));
      expect(controller.strikes, equals(1));
      expect(controller.lastEvent, equals(PitchEvent.swingingStrike));
      expect(controller.phase, equals(AtBatPhase.deadBall));
    });

    test('reticle outside contact radius misses even with perfect timing', () {
      final controller = AtBatController();
      final sol = controller.throwPitch(
        pitchType: PitchType.curveball,
        targetX: 0.0,
        targetZ: 2.0,
      );

      // Place reticle 0.80 ft away (> normalReticleRadius of 0.65 ft).
      controller.setReticle(0.80, 2.0);
      advanceController(controller, sol.flightTime);

      final result = controller.swing(powerSwing: false);

      expect(result.contactMade, isFalse);
      expect(result.timingError, closeTo(0.0, 1e-6));
      expect(result.reticleDistance, closeTo(0.80, 1e-6));
      expect(result.reticleContactQuality, equals(0.0));
      expect(controller.strikes, equals(1));
      expect(controller.phase, equals(AtBatPhase.deadBall));
    });

    test('power swing has tighter timing and reticle bounds but higher exit velocity', () {
      // 1. Timing difference: 0.10s error makes contact on normal swing, whiffs on power.
      final normalTimingCtrl = AtBatController();
      final normalSol = normalTimingCtrl.throwPitch(
        pitchType: PitchType.fourSeamFastball,
        targetX: 0.0,
        targetZ: 2.5,
      );
      normalTimingCtrl.setReticle(0.0, 2.5);
      advanceController(normalTimingCtrl, normalSol.flightTime - 0.10);
      expect(normalTimingCtrl.swing(powerSwing: false).contactMade, isTrue);

      final powerTimingCtrl = AtBatController();
      final powerSol = powerTimingCtrl.throwPitch(
        pitchType: PitchType.fourSeamFastball,
        targetX: 0.0,
        targetZ: 2.5,
      );
      powerTimingCtrl.setReticle(0.0, 2.5);
      advanceController(powerTimingCtrl, powerSol.flightTime - 0.10);
      expect(powerTimingCtrl.swing(powerSwing: true).contactMade, isFalse);

      // 2. Reticle radius difference: 0.55 ft offset hits on normal, whiffs on power.
      final normalReticleCtrl = AtBatController();
      final sol2 = normalReticleCtrl.throwPitch(
        pitchType: PitchType.slider,
        targetX: 0.0,
        targetZ: 2.5,
      );
      normalReticleCtrl.setReticle(0.55, 2.5);
      advanceController(normalReticleCtrl, sol2.flightTime);
      expect(normalReticleCtrl.swing(powerSwing: false).contactMade, isTrue);

      final powerReticleCtrl = AtBatController();
      final sol3 = powerReticleCtrl.throwPitch(
        pitchType: PitchType.slider,
        targetX: 0.0,
        targetZ: 2.5,
      );
      powerReticleCtrl.setReticle(0.55, 2.5);
      advanceController(powerReticleCtrl, sol3.flightTime);
      expect(powerReticleCtrl.swing(powerSwing: true).contactMade, isFalse);

      // 3. Squared-up power swing produces higher exit velocity and launch angle.
      final normalBarrel = AtBatController();
      final solN = normalBarrel.throwPitch(
        pitchType: PitchType.fourSeamFastball,
        targetX: 0.0,
        targetZ: 2.5,
      );
      normalBarrel.setReticle(0.0, 2.5);
      advanceController(normalBarrel, solN.flightTime);
      final resN = normalBarrel.swing(powerSwing: false);

      final powerBarrel = AtBatController();
      final solP = powerBarrel.throwPitch(
        pitchType: PitchType.fourSeamFastball,
        targetX: 0.0,
        targetZ: 2.5,
      );
      powerBarrel.setReticle(0.0, 2.5);
      advanceController(powerBarrel, solP.flightTime);
      final resP = powerBarrel.swing(powerSwing: true);

      expect(resN.contactQuality, closeTo(1.0, 1e-6));
      expect(resP.contactQuality, closeTo(1.0, 1e-6));
      expect(resP.exitVelocityMph!, greaterThan(resN.exitVelocityMph!));
      expect(resP.launchAngleDeg!, greaterThan(resN.launchAngleDeg!));
    });

    test('reticle vertical offset governs launch angle (under = fly ball, over = grounder)', () {
      // Reticle below ball -> lifted fly ball.
      final underCtrl = AtBatController();
      final underSol = underCtrl.throwPitch(
        pitchType: PitchType.fourSeamFastball,
        targetX: 0.0,
        targetZ: 2.5,
      );
      underCtrl.setReticle(0.0, 2.1); // 0.4 ft below ball
      advanceController(underCtrl, underSol.flightTime);
      final flyRes = underCtrl.swing(powerSwing: false);

      // Reticle above ball -> chopped ground ball.
      final overCtrl = AtBatController();
      final overSol = overCtrl.throwPitch(
        pitchType: PitchType.fourSeamFastball,
        targetX: 0.0,
        targetZ: 2.5,
      );
      overCtrl.setReticle(0.0, 2.95); // 0.45 ft above ball
      advanceController(overCtrl, overSol.flightTime);
      final groundRes = overCtrl.swing(powerSwing: false);

      expect(flyRes.contactMade, isTrue);
      expect(groundRes.contactMade, isTrue);
      expect(flyRes.launchAngleDeg!, greaterThan(30.0));
      expect(groundRes.launchAngleDeg!, lessThan(0.0));
      expect(underCtrl.ball.velocity.z, greaterThan(0.0));
      expect(overCtrl.ball.velocity.z, lessThan(0.0));
    });
  });

  group('AtBatController — early/late spray angles', () {
    test('right-handed batter pulls early swings to left (-x) and pushes late swings to right (+x)', () {
      // Early swing -> left field (negative spray angle, negative vx).
      final earlyCtrl = AtBatController(batterHandedness: BatterHandedness.right);
      final earlySol = earlyCtrl.throwPitch(
        pitchType: PitchType.fourSeamFastball,
        targetX: 0.0,
        targetZ: 2.5,
      );
      earlyCtrl.setReticle(0.0, 2.5);
      advanceController(earlyCtrl, earlySol.flightTime - 0.05);
      final earlyRes = earlyCtrl.swing(powerSwing: false);

      // Perfect timing -> center field (~0° spray angle, vx ≈ 0).
      final perfectCtrl = AtBatController(batterHandedness: BatterHandedness.right);
      final perfectSol = perfectCtrl.throwPitch(
        pitchType: PitchType.fourSeamFastball,
        targetX: 0.0,
        targetZ: 2.5,
      );
      perfectCtrl.setReticle(0.0, 2.5);
      advanceController(perfectCtrl, perfectSol.flightTime);
      final perfectRes = perfectCtrl.swing(powerSwing: false);

      // Late swing -> right field (positive spray angle, positive vx).
      final lateCtrl = AtBatController(batterHandedness: BatterHandedness.right);
      final lateSol = lateCtrl.throwPitch(
        pitchType: PitchType.fourSeamFastball,
        targetX: 0.0,
        targetZ: 2.5,
      );
      lateCtrl.setReticle(0.0, 2.5);
      advanceController(lateCtrl, lateSol.flightTime + 0.05);
      final lateRes = lateCtrl.swing(powerSwing: false);

      expect(earlyRes.contactMade, isTrue);
      expect(earlyRes.isFoul, isFalse);
      expect(earlyRes.timingError, closeTo(-0.05, 1e-6));
      expect(earlyRes.sprayAngleDeg!, lessThan(-15.0));
      expect(earlyRes.sprayAngleDeg!, greaterThan(-45.0));
      expect(earlyCtrl.ball.velocity.x, lessThan(0.0));
      expect(earlyCtrl.ball.velocity.y, greaterThan(0.0));

      expect(perfectRes.contactMade, isTrue);
      expect(perfectRes.isFoul, isFalse);
      expect(perfectRes.sprayAngleDeg!, closeTo(0.0, 1e-5));
      expect(perfectCtrl.ball.velocity.x, closeTo(0.0, 1e-4));
      expect(perfectCtrl.ball.velocity.y, greaterThan(0.0));

      expect(lateRes.contactMade, isTrue);
      expect(lateRes.isFoul, isFalse);
      expect(lateRes.timingError, closeTo(0.05, 1e-6));
      expect(lateRes.sprayAngleDeg!, greaterThan(15.0));
      expect(lateRes.sprayAngleDeg!, lessThan(45.0));
      expect(lateCtrl.ball.velocity.x, greaterThan(0.0));
      expect(lateCtrl.ball.velocity.y, greaterThan(0.0));

      // Symmetric timing errors produce equal and opposite spray angles.
      expect(earlyRes.sprayAngleDeg!, closeTo(-lateRes.sprayAngleDeg!, 1e-5));
    });

    test('left-handed batter mirrors spray direction (early pulls to +x, late pushes to -x)', () {
      final earlyLefty = AtBatController(batterHandedness: BatterHandedness.left);
      final sol1 = earlyLefty.throwPitch(
        pitchType: PitchType.changeup,
        targetX: 0.0,
        targetZ: 2.5,
      );
      earlyLefty.setReticle(0.0, 2.5);
      advanceController(earlyLefty, sol1.flightTime - 0.05);
      final earlyRes = earlyLefty.swing(powerSwing: false);

      final lateLefty = AtBatController(batterHandedness: BatterHandedness.left);
      final sol2 = lateLefty.throwPitch(
        pitchType: PitchType.changeup,
        targetX: 0.0,
        targetZ: 2.5,
      );
      lateLefty.setReticle(0.0, 2.5);
      advanceController(lateLefty, sol2.flightTime + 0.05);
      final lateRes = lateLefty.swing(powerSwing: false);

      expect(earlyRes.sprayAngleDeg!, greaterThan(15.0));
      expect(earlyLefty.ball.velocity.x, greaterThan(0.0));
      expect(lateRes.sprayAngleDeg!, lessThan(-15.0));
      expect(lateLefty.ball.velocity.x, lessThan(0.0));
    });
  });
}
