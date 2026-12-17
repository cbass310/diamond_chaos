import 'dart:io';

import 'package:diamond_chaos/game/diamond_chaos_game.dart';
import 'package:diamond_chaos/main.dart';
import 'package:diamond_chaos/sim/at_bat_controller.dart';
import 'package:diamond_chaos/sim/pitch_meter.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('Pure-Dart 3-Click MvpPitchMeter', () {
    test('pitch_meter.dart has zero Flutter, Flame, or dart:ui imports', () {
      final src = File('lib/sim/pitch_meter.dart').readAsStringSync();
      expect(src.contains('package:flutter'), isFalse);
      expect(src.contains('package:flame'), isFalse);
      expect(src.contains('dart:ui'), isFalse);
    });

    test('Press 1 rises power, Press 2 locks power & drops needle, Press 3 locks green pinpoint', () {
      final meter = MvpPitchMeter();
      expect(meter.stage, equals(PitchMeterStage.idle));

      // Press 1: rising power.
      expect(meter.press(), isNull);
      expect(meter.stage, equals(PitchMeterStage.risingPower));
      final startCursor = meter.cursor;

      meter.update(0.45);
      expect(meter.cursor, greaterThan(startCursor));

      // Press 2: lock power and send needle sweeping downward.
      expect(meter.press(), isNull);
      expect(meter.stage, equals(PitchMeterStage.fallingAccuracy));
      expect(meter.lockedPower, greaterThan(0.55));

      // Step needle down right into the green zone center (0.18).
      while (meter.cursor > MvpPitchMeter.greenCenter + 0.01) {
        meter.update(0.01);
      }

      // Press 3: lock accuracy in green zone!
      final result = meter.press();
      expect(result, isNotNull);
      expect(meter.stage, equals(PitchMeterStage.locked));
      expect(result!.zone, equals(PitchMeterAccuracyZone.greenPerfect));
      expect(result.accuracyScore, greaterThan(0.85));
      expect(result.speedMultiplier, greaterThan(0.99));

      final resolved = result.resolveTarget(aimedX: 0.70, aimedZ: 2.0);
      expect(resolved.targetX, closeTo(0.70, 0.05));
      expect(resolved.targetZ, closeTo(2.0, 0.05));
    });

    test('stopping too early in red creates a hanging meatball; letting needle fall to 0 creates a wild pitch', () {
      // Early red miss -> hanging meatball pulled toward heart of zone!
      final earlyMeter = MvpPitchMeter();
      earlyMeter.press();
      earlyMeter.update(0.50);
      earlyMeter.press(); // lock high power (~0.78)
      // Immediately press 3 while still far above yellowMax -> hanging meatball!
      final meatball = earlyMeter.press()!;
      expect(meatball.zone, equals(PitchMeterAccuracyZone.redMiss));
      expect(meatball.isHangingMeatball, isTrue);
      expect(meatball.breakMultiplier, lessThan(0.65));
      final hangerPos = meatball.resolveTarget(aimedX: 0.90, aimedZ: 1.5);
      expect(hangerPos.targetX.abs(), lessThan(0.25));

      // Late red miss -> auto-locks at 0.0 as wild pitch outside the zone!
      final lateMeter = MvpPitchMeter();
      lateMeter.press();
      lateMeter.update(0.35);
      lateMeter.press();
      PitchMeterResult? wild;
      for (var i = 0; i < 120 && wild == null; i++) {
        wild = lateMeter.update(0.02);
      }
      expect(wild, isNotNull);
      expect(wild!.zone, equals(PitchMeterAccuracyZone.redMiss));
      expect(wild.isHangingMeatball, isFalse);
      final wildPos = wild.resolveTarget(aimedX: 0.80, aimedZ: 2.5);
      expect(wildPos.targetX, greaterThan(1.5));
    });
  });

  group('MVP Baseball 2005 Interactive Gameplay Integration', () {
    testWidgets(
      '3-click keyboard pitching (WASD aim + Enter x3), held W/S directional hitting, 60ms hit-stop & timing popup',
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

        // 1. Select Slider via [3] and aim pitch cursor with WASD.
        await tester.sendKeyEvent(LogicalKeyboardKey.digit3);
        await tester.pump();
        expect(game.selectedPitch, equals(PitchType.slider));

        await tester.sendKeyEvent(LogicalKeyboardKey.keyD);
        await tester.pump();
        expect(game.pitchTargetX, greaterThan(0.0));

        // Re-center aim for clean test swing later.
        game.setPitchTarget(0.0, 2.5);

        // 2. Drive full 3-Click MVP Pitch Meter with Enter key!
        await tester.sendKeyEvent(LogicalKeyboardKey.enter); // Press 1: rise
        await tester.pump();
        expect(game.pitchMeter.stage, equals(PitchMeterStage.risingPower));
        // Pitch wheel hides while curved meter next to pitcher is active!
        expect(find.byKey(const Key('pitch_icon_wheel')), findsNothing);

        game.update(0.35);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter); // Press 2: lock power
        await tester.pump();
        expect(game.pitchMeter.stage, equals(PitchMeterStage.fallingAccuracy));

        while (game.pitchMeter.cursor > MvpPitchMeter.greenCenter + 0.01) {
          game.update(0.01);
        }
        await tester.sendKeyEvent(LogicalKeyboardKey.enter); // Press 3: lock green & throw!
        await tester.pump();

        expect(game.controller.phase, equals(AtBatPhase.pitchInFlight));

        // 3. Hold W (Up = Fly Ball bias) and press Space for a clean directional swing!
        await tester.sendKeyDownEvent(LogicalKeyboardKey.keyW);
        await tester.pump();
        expect(game.directionalAimZ, closeTo(1.0, 1e-6));

        // Re-center reticle height slightly to isolate aimZ fly-ball boost, then advance to plate.
        game.moveReticleWorld(0.0, 2.5);
        game.update(game.controller.activePitch!.flightTime);
        await tester.sendKeyEvent(LogicalKeyboardKey.space);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.keyW);
        await tester.pump();

        expect(game.controller.phase, equals(AtBatPhase.ballInPlay));
        expect(game.controller.lastSwing?.contactMade, isTrue);
        expect(game.controller.lastSwing!.aimZ, closeTo(1.0, 1e-6));
        expect(game.controller.lastSwing!.launchAngleDeg!, greaterThan(20.0));
        expect(game.lastTimingPopupLabel, equals('PERFECT'));
        expect(
          game.hitStopRemaining,
          closeTo(DiamondChaosGame.solidContactHitStopSec, 1e-6),
        );
        expect(game.shakeRemaining, greaterThan(0.0));

        // Verify 60ms hit-stop freezes physics briefly, then resumes smoothly!
        final frozenPos = game.controller.ball.position;
        game.update(0.030);
        expect(game.controller.ball.position.y, closeTo(frozenPos.y, 1e-6));
        expect(game.hitStopRemaining, closeTo(0.030, 1e-6));
        game.update(0.050); // finishes remaining 30ms hit-stop + steps 20ms of flight
        expect(game.hitStopRemaining, equals(0.0));
        expect(game.controller.ball.position.y, greaterThan(frozenPos.y));
      },
    );
  });
}
