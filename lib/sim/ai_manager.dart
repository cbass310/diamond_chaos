import 'dart:math' as math;

import 'at_bat_controller.dart';
import 'game_controller.dart';

/// Pitch type, strike-zone location, and execution quality selected by the CPU.
class CpuPitchDecision {
  const CpuPitchDecision({
    required this.pitchType,
    required this.targetX,
    required this.targetZ,
    required this.accuracy,
  });

  final PitchType pitchType;
  final double targetX;
  final double targetZ;

  /// Execution accuracy (`0.0..1.0`).
  final double accuracy;
}

/// CPU batter's pre-computed swing/take decision and execution targets for an
/// incoming pitch.
class CpuSwingPlan {
  const CpuSwingPlan({
    required this.shouldSwing,
    required this.powerSwing,
    required this.triggerTimeSec,
    required this.reticleX,
    required this.reticleZ,
    required this.aimX,
    required this.aimZ,
  });

  static const CpuSwingPlan take = CpuSwingPlan(
    shouldSwing: false,
    powerSwing: false,
    triggerTimeSec: double.infinity,
    reticleX: 0.0,
    reticleZ: 2.5,
    aimX: 0.0,
    aimZ: 0.0,
  );

  final bool shouldSwing;
  final bool powerSwing;

  /// Pitch elapsed time (seconds) when the CPU triggers its swing.
  final double triggerTimeSec;

  final double reticleX;
  final double reticleZ;
  final double aimX;
  final double aimZ;
}

/// Pure-Dart AI manager driving CPU pitching (count-aware pitch selection and
/// targeting), CPU batting (vision/contact/power swing & timing decisions),
/// CPU baserunning (tag-ups & extra-base advances), and throw-target selection.
class AiManager {
  AiManager({int? seed, math.Random? random})
    : _rng = random ?? math.Random(seed ?? 2005);

  final math.Random _rng;

  /// Selects the CPU pitcher's next pitch type and target strike-zone coordinate
  /// based on the ball/strike count, pitcher ratings, batter profile, and fatigue.
  CpuPitchDecision decidePitch({
    required int balls,
    required int strikes,
    required Player pitcher,
    required Player batter,
    StrikeZone strikeZone = const StrikeZone(),
    PitcherFatigueState? fatigue,
  }) {
    final isBehind = balls >= 2 && balls > strikes;
    final isTwoStrikes = strikes >= 2;
    final fatigueFactor = fatigue?.fatigueFactor ?? 0.0;

    // 1. Choose pitch type weighted by count & pitcher strengths.
    final PitchType pitchType;
    final roll = _rng.nextDouble();

    if (isBehind) {
      // Behind in count (2-0, 3-0, 3-1): challenge with fastballs to avoid walks.
      if (roll < 0.72) {
        pitchType = PitchType.fourSeamFastball;
      } else if (roll < 0.88) {
        pitchType = PitchType.changeup;
      } else {
        pitchType = PitchType.slider;
      }
    } else if (isTwoStrikes) {
      // Put-away count: lean on breaking balls & offspeed stuff.
      final breakBias = (pitcher.breakRating / 100.0) * 0.12;
      if (roll < 0.34 + breakBias) {
        pitchType = PitchType.slider;
      } else if (roll < 0.62 + breakBias) {
        pitchType = PitchType.curveball;
      } else if (roll < 0.82) {
        pitchType = PitchType.changeup;
      } else {
        pitchType = PitchType.fourSeamFastball;
      }
    } else {
      // Neutral / early count: balanced arsenal skewed slightly by velocity vs break.
      final fastballWeight = 0.42 + (pitcher.velocity - pitcher.breakRating) * 0.002;
      if (roll < fastballWeight) {
        pitchType = PitchType.fourSeamFastball;
      } else if (roll < fastballWeight + 0.22) {
        pitchType = PitchType.slider;
      } else if (roll < fastballWeight + 0.40) {
        pitchType = PitchType.changeup;
      } else {
        pitchType = PitchType.curveball;
      }
    }

    // 2. Choose strike-zone target location based on count strategy.
    double targetX;
    double targetZ;

    if (isBehind) {
      // Aim safely inside the heart/inner two-thirds of the strike zone.
      targetX = _signedRandom() * (strikeZone.halfWidth * 0.58);
      targetZ =
          strikeZone.centerZ +
          _signedRandom() * ((strikeZone.topZ - strikeZone.bottomZ) * 0.28);
    } else if (isTwoStrikes) {
      // Paint corners or expand slightly outside/low for a chase pitch.
      final expand = _rng.nextDouble() < 0.48;
      final side = _rng.nextBool() ? 1.0 : -1.0;
      targetX = expand
          ? side * (strikeZone.halfWidth + 0.12 + _rng.nextDouble() * 0.28)
          : side * (strikeZone.halfWidth * (0.65 + _rng.nextDouble() * 0.30));
      targetZ = pitchType == PitchType.curveball || pitchType == PitchType.changeup
          ? strikeZone.bottomZ + (expand ? -0.18 : 0.15) + _rng.nextDouble() * 0.30
          : strikeZone.bottomZ +
                _rng.nextDouble() * (strikeZone.topZ - strikeZone.bottomZ);
    } else {
      // Work edges & middle thirds.
      targetX = _signedRandom() * (strikeZone.halfWidth * 0.92);
      targetZ =
          strikeZone.bottomZ +
          0.15 +
          _rng.nextDouble() * (strikeZone.topZ - strikeZone.bottomZ - 0.30);
    }

    // Apply slight command scatter when pitcher is fatigued.
    final accuracy = (0.92 - fatigueFactor * 0.35 - _rng.nextDouble() * 0.15)
        .clamp(0.25, 1.0);
    final scatter = (1.0 - accuracy) * 0.42;
    targetX = (targetX + _signedRandom() * scatter).clamp(-1.35, 1.35);
    targetZ = (targetZ + _signedRandom() * scatter).clamp(1.0, 4.0);

    return CpuPitchDecision(
      pitchType: pitchType,
      targetX: targetX,
      targetZ: targetZ,
      accuracy: accuracy,
    );
  }

  /// Plans a CPU batter's swing-or-take decision, timing error, reticle aim,
  /// and directional bias for an incoming [pitch] based on [batter] ratings.
  CpuSwingPlan planSwing({
    required Player batter,
    required PitchTrajectorySolution pitch,
    required int balls,
    required int strikes,
    StrikeZone strikeZone = const StrikeZone(),
  }) {
    final px = pitch.targetPosition.x;
    final pz = pitch.targetPosition.z;
    final inZone = strikeZone.contains(px, pz);

    final visionNorm = batter.vision / 100.0;
    final contactNorm = batter.contact / 100.0;
    final powerNorm = batter.power / 100.0;

    // Compute swing probability from zone location, batter vision, and count.
    double swingProb;
    if (inZone) {
      swingProb = 0.62 + visionNorm * 0.24;
      if (strikes >= 2) {
        swingProb = 0.94; // Protect the plate with 2 strikes!
      } else if (balls == 3 && strikes == 0) {
        swingProb *= 0.35; // Green-light take on 3-0.
      }
    } else {
      // Distance outside the strike zone reduces chase probability sharply.
      final outX = math.max(0.0, px.abs() - strikeZone.halfWidth);
      final outZ = pz < strikeZone.bottomZ
          ? (strikeZone.bottomZ - pz)
          : math.max(0.0, pz - strikeZone.topZ);
      final outsideDist = math.sqrt(outX * outX + outZ * outZ);

      // High-vision hitters lay off balls outside the zone much better!
      final baseChase = (0.52 - visionNorm * 0.42).clamp(0.04, 0.55);
      final distFalloff = math.exp(-outsideDist * 2.4);
      swingProb = baseChase * distFalloff;
      if (strikes >= 2 && outsideDist < 0.35) {
        swingProb = (swingProb + 0.16).clamp(0.0, 0.85);
      }
      if (balls == 3 && strikes == 0) {
        swingProb *= 0.15;
      }
    }

    if (_rng.nextDouble() > swingProb) {
      return CpuSwingPlan.take;
    }

    // Power swing preference: sluggers swing for power when ahead/even,
    // contact swing to protect with 2 strikes.
    final powerProb = strikes >= 2
        ? powerNorm * 0.25
        : (powerNorm * 0.72 + (balls > strikes ? 0.15 : 0.0)).clamp(0.05, 0.88);
    final powerSwing = _rng.nextDouble() < powerProb;

    // Timing jitter decreases substantially for high-contact / high-vision batters.
    final maxJitter = 0.105 - (contactNorm * 0.055 + visionNorm * 0.025);
    final timingError = _signedRandom() * maxJitter;
    final triggerTimeSec = math.max(0.05, pitch.flightTime + timingError);

    // Reticle tracking error shrinks with batter contact & vision.
    final reticleJitter = 0.48 - (contactNorm * 0.24 + visionNorm * 0.14);
    final reticleX = (px + _signedRandom() * reticleJitter).clamp(-1.5, 1.5);
    final reticleZ = (pz + _signedRandom() * reticleJitter).clamp(0.9, 4.1);

    // Directional influence: sluggers lift slightly; contact hitters stay level.
    final aimX = _signedRandom() * 0.35;
    final aimZ = ((powerNorm - 0.5) * 0.7 + _signedRandom() * 0.2).clamp(-1.0, 1.0);

    return CpuSwingPlan(
      shouldSwing: true,
      powerSwing: powerSwing,
      triggerTimeSec: triggerTimeSec,
      reticleX: reticleX,
      reticleZ: reticleZ,
      aimX: aimX,
      aimZ: aimZ,
    );
  }

  /// Drives CPU baserunning decisions on [baserunning] during an active play
  /// based on the current [ballPosition] and caught-fly-ball status.
  void updateBaserunning({
    required BaserunningController baserunning,
    required Vec3 ballPosition,
    required bool ballInOutfield,
  }) {
    final runners = baserunning.activeRunners;
    if (runners.isEmpty) {
      return;
    }

    if (baserunning.flyBallCaught) {
      for (final r in runners) {
        if (r.mustTagUp && !r.isTaggedUp) {
          // Immediately retreat to retouch origin base so defense can't appeal!
          baserunning.retreatRunner(r);
        } else if (r.isTaggedUp &&
            r.originBase == Base.third &&
            ballPosition.y >= 185.0) {
          // Tag up and score from 3rd on a deep fly ball (sacrifice fly)!
          baserunning.advanceRunner(r);
        } else if (r.isTaggedUp &&
            r.originBase == Base.second &&
            ballPosition.y >= 245.0 &&
            r.player.speed >= 70) {
          // Fast runner tags from 2nd to 3rd on a very deep fly ball.
          baserunning.advanceRunner(r);
        }
      }
      return;
    }

    // Ball is live on the ground or bouncing in the outfield.
    if (ballInOutfield && ballPosition.y >= 175.0) {
      for (final r in runners) {
        // Send runners aggressively when ball is deep in the outfield.
        if (r.baseProgress >= 2.0 && r.targetBaseProgress < 4.0) {
          if (r.baseProgress >= 2.8 ||
              (r.player.speed >= 72 && ballPosition.y >= 215.0)) {
            baserunning.advanceRunner(r);
          }
        } else if (r.baseProgress >= 1.0 &&
            r.targetBaseProgress < 3.0 &&
            ballPosition.y >= 230.0 &&
            r.player.speed >= 68) {
          baserunning.advanceRunner(r);
        }
      }
    }
  }

  /// Picks the smartest throw target base (`Home`, `3B`, `2B`, or `1B`) when
  /// the CPU is on defense based on active baserunners.
  Base chooseThrowTarget({
    required BaserunningController baserunning,
  }) {
    final runners = baserunning.activeRunners;
    if (runners.isEmpty) {
      return Base.first;
    }

    // Prioritize throwing out the lead forced runner or a runner heading home!
    for (final r in runners) {
      if (r.targetBaseProgress >= 3.9 && r.baseProgress < 3.85) {
        return Base.home;
      }
    }
    for (final r in runners) {
      if (r.isForced && r.forcedBaseIndex == 3 && r.baseProgress < 2.85) {
        return Base.third;
      }
    }
    for (final r in runners) {
      if (r.isForced && r.forcedBaseIndex == 2 && r.baseProgress < 1.85) {
        return Base.second;
      }
    }
    return Base.first;
  }

  double _signedRandom() => _rng.nextDouble() * 2.0 - 1.0;
}
