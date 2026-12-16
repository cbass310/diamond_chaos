import 'dart:math' as math;

import 'ball_physics.dart';
import 'pitch_type.dart';

export 'ball_physics.dart';
export 'pitch_type.dart';

/// Current phase of an at-bat simulation.
enum AtBatPhase {
  selectingPitch,
  pitchInFlight,
  ballInPlay,
  deadBall,
}

/// Handedness of the batter at the plate.
enum BatterHandedness {
  right,
  left,
}

/// High-level outcome of the current at-bat.
enum AtBatOutcome {
  inProgress,
  strikeout,
  walk,
  ballInPlay,
}

/// Event recorded for the most recent pitch or swing.
enum PitchEvent {
  none,
  calledBall,
  calledStrike,
  swingingStrike,
  foulBall,
  fairContact,
}

/// Strike-zone bounds at home plate (`y = 0`), measured in feet.
class StrikeZone {
  const StrikeZone({
    this.halfWidth = 0.83,
    this.bottomZ = 1.5,
    this.topZ = 3.5,
  });

  /// Horizontal half-width from center of home plate (plate half-width + ball radius).
  final double halfWidth;

  /// Bottom height of the strike zone in feet.
  final double bottomZ;

  /// Top height of the strike zone in feet.
  final double topZ;

  /// Vertical midpoint of the strike zone in feet.
  double get centerZ => (bottomZ + topZ) * 0.5;

  /// Returns `true` if `(x, z)` lies within the strike zone.
  bool contains(double x, double z) =>
      x.abs() <= halfWidth && z >= bottomZ && z <= topZ;
}

/// Solved initial kinematics for a pitch targeting a strike-zone coordinate.
class PitchTrajectorySolution {
  const PitchTrajectorySolution({
    required this.pitchType,
    required this.releasePosition,
    required this.targetPosition,
    required this.initialVelocity,
    required this.flightTime,
  });

  final PitchType pitchType;
  final Vec3 releasePosition;
  final Vec3 targetPosition;

  /// Solved initial velocity vector in ft/s whose magnitude equals [pitchType.speedFps].
  final Vec3 initialVelocity;

  /// Exact flight time (seconds) from [releasePosition] to [targetPosition].
  final double flightTime;
}

/// Detailed result returned by [AtBatController.swing].
class SwingResult {
  const SwingResult({
    required this.contactMade,
    required this.isFoul,
    required this.powerSwing,
    required this.timingError,
    required this.reticleDistance,
    required this.reticleContactQuality,
    required this.contactQuality,
    required this.sprayAngleDeg,
    required this.launchAngleDeg,
    required this.exitVelocityMph,
  });

  /// Whether bat-to-ball contact occurred.
  final bool contactMade;

  /// Whether contact went foul (`|sprayAngleDeg| > 45°`).
  final bool isFoul;

  /// Whether the swing used power-swing tuning.
  final bool powerSwing;

  /// Timing error in seconds (`< 0` = early, `0` = perfect, `> 0` = late).
  final double timingError;

  /// Distance in feet between the batting reticle and the ball at home plate.
  final double reticleDistance;

  /// Reticle-only contact quality (`0.0` outside radius .. `1.0` dead center).
  final double reticleContactQuality;

  /// Combined contact quality (`0.0` .. `1.0`) factoring reticle accuracy and timing.
  final double contactQuality;

  /// Horizontal spray angle in degrees (`0°` = center field, `< 0°` = left field,
  /// `> 0°` = right field). `null` on a swing-and-miss.
  final double? sprayAngleDeg;

  /// Vertical launch angle in degrees above horizontal. `null` on a swing-and-miss.
  final double? launchAngleDeg;

  /// Batted-ball exit velocity in MPH. `null` on a swing-and-miss.
  final double? exitVelocityMph;
}

/// Pure-Dart controller managing an at-bat lifecycle, count, pitch trajectory
/// solving, and batting contact physics.
class AtBatController {
  AtBatController({
    this.strikeZone = const StrikeZone(),
    this.batterHandedness = BatterHandedness.right,
    BallPhysics? ball,
    double? initialReticleX,
    double? initialReticleZ,
  }) : ball = ball ?? BallPhysics(),
       _reticleX = initialReticleX ?? 0.0,
       _reticleZ = initialReticleZ ?? strikeZone.centerZ;

  /// Pitcher's mound distance from home plate in feet.
  static const double moundY = 60.5;

  /// Default pitch release position in feet (`x = 0`, `y = 60.5`, `z = 6.0`).
  static const Vec3 defaultReleasePosition = Vec3(0.0, moundY, 6.0);

  /// Half-window for contact timing on a normal swing (seconds).
  static const double normalTimingWindow = 0.12;

  /// Half-window for contact timing on a power swing (seconds).
  static const double powerTimingWindow = 0.085;

  /// Time after plate crossing before an unswung pitch is caught by the catcher (seconds).
  static const double catcherCatchDelay = 0.20;

  /// Reticle contact radius for a normal swing (feet).
  static const double normalReticleRadius = 0.65;

  /// Reticle contact radius for a power swing (feet).
  static const double powerReticleRadius = 0.45;

  /// Maximum spray angle at the extreme edge of the timing window (degrees).
  static const double maxSprayAngleDeg = 58.0;

  /// Fair/foul boundary angle from center field (degrees).
  static const double foulLineAngleDeg = 45.0;

  /// Maximum time a ball remains in play before auto-transitioning to dead ball (seconds).
  static const double maxBallInPlayDuration = 12.0;

  /// Strike-zone configuration at home plate.
  final StrikeZone strikeZone;

  /// Batter handedness (affects pull/opposite-field spray direction).
  final BatterHandedness batterHandedness;

  /// 3D ball physics instance driven by this controller.
  final BallPhysics ball;

  AtBatPhase _phase = AtBatPhase.selectingPitch;
  AtBatOutcome _outcome = AtBatOutcome.inProgress;
  PitchEvent _lastEvent = PitchEvent.none;

  int _balls = 0;
  int _strikes = 0;

  double _reticleX;
  double _reticleZ;

  PitchTrajectorySolution? _activePitch;
  double _pitchElapsedTime = 0.0;
  double _playElapsedTime = 0.0;
  SwingResult? _lastSwing;

  AtBatPhase get phase => _phase;
  AtBatOutcome get outcome => _outcome;
  PitchEvent get lastEvent => _lastEvent;

  int get balls => _balls;
  int get strikes => _strikes;

  double get reticleX => _reticleX;
  double get reticleZ => _reticleZ;

  PitchTrajectorySolution? get activePitch => _activePitch;
  double get pitchElapsedTime => _pitchElapsedTime;
  SwingResult? get lastSwing => _lastSwing;

  /// Updates the batter's aiming reticle position in the strike-zone plane (feet).
  void setReticle(double x, double z) {
    _reticleX = x;
    _reticleZ = z;
  }

  /// Solves the exact initial velocity and flight time required for a pitch of
  /// [pitchType] released at [releasePosition] to cross `(targetX, plateY, targetZ)`
  /// under gravity and the pitch's 3D Magnus break acceleration.
  static PitchTrajectorySolution solvePitchTrajectory({
    required PitchType pitchType,
    required double targetX,
    required double targetZ,
    Vec3 releasePosition = defaultReleasePosition,
    double plateY = 0.0,
  }) {
    final target = Vec3(targetX, plateY, targetZ);
    final dp = target - releasePosition;
    final accel = BallPhysics.gravityVector + pitchType.magnusAcceleration;
    final speed = pitchType.speedFps;

    final a = 0.25 * accel.lengthSquared;
    final b = -(speed * speed + dp.dot(accel));
    final c = dp.lengthSquared;

    final double flightTime;
    if (a < 1e-12) {
      flightTime = dp.length / speed;
    } else {
      final discriminant = b * b - 4.0 * a * c;
      if (discriminant < 0.0) {
        throw ArgumentError(
          'Target $target is unreachable from $releasePosition '
          'for ${pitchType.displayName} at ${pitchType.speedMph} MPH.',
        );
      }
      // Smaller positive root yields the direct (low-arc) pitch trajectory.
      final u = (-b - math.sqrt(discriminant)) / (2.0 * a);
      if (u <= 0.0) {
        throw ArgumentError('No valid positive flight time for target $target.');
      }
      flightTime = math.sqrt(u);
    }

    final initialVelocity = dp / flightTime - accel * (0.5 * flightTime);

    return PitchTrajectorySolution(
      pitchType: pitchType,
      releasePosition: releasePosition,
      targetPosition: target,
      initialVelocity: initialVelocity,
      flightTime: flightTime,
    );
  }

  /// Solves and throws a pitch aimed at `(targetX, 0, targetZ)` at home plate.
  ///
  /// Transitions [phase] from [AtBatPhase.selectingPitch] to [AtBatPhase.pitchInFlight].
  PitchTrajectorySolution throwPitch({
    required PitchType pitchType,
    required double targetX,
    required double targetZ,
    Vec3 releasePosition = defaultReleasePosition,
  }) {
    if (_phase != AtBatPhase.selectingPitch) {
      throw StateError(
        'Cannot throw pitch during phase $_phase. '
        'Call prepareNextPitch() or resetAtBat() first.',
      );
    }

    final solution = solvePitchTrajectory(
      pitchType: pitchType,
      targetX: targetX,
      targetZ: targetZ,
      releasePosition: releasePosition,
    );

    _activePitch = solution;
    _pitchElapsedTime = 0.0;
    _playElapsedTime = 0.0;
    _lastSwing = null;
    _lastEvent = PitchEvent.none;

    ball.launch(
      position: solution.releasePosition,
      velocity: solution.initialVelocity,
      spinAcceleration: pitchType.magnusAcceleration,
    );

    _phase = AtBatPhase.pitchInFlight;
    return solution;
  }

  /// Advances the active simulation by [dt] seconds.
  void update(double dt) {
    if (dt < 0.0) {
      throw ArgumentError.value(dt, 'dt', 'Time step must be non-negative.');
    }
    if (dt == 0.0) {
      return;
    }

    switch (_phase) {
      case AtBatPhase.selectingPitch:
      case AtBatPhase.deadBall:
        return;

      case AtBatPhase.pitchInFlight:
        _pitchElapsedTime += dt;
        ball.step(dt);

        final pitch = _activePitch!;
        if (_pitchElapsedTime > pitch.flightTime + catcherCatchDelay) {
          _resolveTakenPitch(pitch);
        }

      case AtBatPhase.ballInPlay:
        _playElapsedTime += dt;
        ball.step(dt);

        if (ball.isAtRest || _playElapsedTime >= maxBallInPlayDuration) {
          _phase = AtBatPhase.deadBall;
        }
    }
  }

  /// Executes a batter swing during [AtBatPhase.pitchInFlight].
  ///
  /// Calculates timing error relative to plate arrival, reticle contact quality,
  /// spray angle, and launch angle. Launches the batted ball into
  /// [AtBatPhase.ballInPlay] on fair contact, or transitions to [AtBatPhase.deadBall]
  /// on a whiff or foul ball.
  SwingResult swing({bool powerSwing = false}) {
    if (_phase != AtBatPhase.pitchInFlight) {
      throw StateError(
        'Cannot swing unless a pitch is in flight (current phase: $_phase).',
      );
    }

    final pitch = _activePitch!;
    final maxTimingWindow = powerSwing ? powerTimingWindow : normalTimingWindow;
    final reticleRadius = powerSwing ? powerReticleRadius : normalReticleRadius;

    final timingError = _pitchElapsedTime - pitch.flightTime;
    final plateX = pitch.targetPosition.x;
    final plateZ = pitch.targetPosition.z;

    final dx = plateX - _reticleX;
    final dz = plateZ - _reticleZ;
    final reticleDistance = math.sqrt(dx * dx + dz * dz);
    final reticleContactQuality =
        (1.0 - reticleDistance / reticleRadius).clamp(0.0, 1.0);

    // Swing-and-miss check: outside timing window or outside reticle radius.
    if (timingError.abs() > maxTimingWindow || reticleDistance > reticleRadius) {
      final miss = SwingResult(
        contactMade: false,
        isFoul: false,
        powerSwing: powerSwing,
        timingError: timingError,
        reticleDistance: reticleDistance,
        reticleContactQuality: reticleContactQuality,
        contactQuality: 0.0,
        sprayAngleDeg: null,
        launchAngleDeg: null,
        exitVelocityMph: null,
      );
      _lastSwing = miss;
      _recordStrike(PitchEvent.swingingStrike);
      _phase = AtBatPhase.deadBall;
      return miss;
    }

    // Contact quality combines reticle accuracy and timing precision.
    final timingQuality =
        (1.0 - timingError.abs() / maxTimingWindow).clamp(0.0, 1.0);
    final contactQuality =
        math.sqrt(reticleContactQuality * timingQuality).clamp(0.0, 1.0);

    // Spray angle: for a right-handed batter, early (< 0) pulls to left field (< 0)
    // and late (> 0) pushes to right field (> 0). Reversed for left-handed batters.
    final timingNorm = (timingError / maxTimingWindow).clamp(-1.0, 1.0);
    final handSign = batterHandedness == BatterHandedness.right ? 1.0 : -1.0;
    final sprayAngleDeg = handSign * timingNorm * maxSprayAngleDeg;

    // Launch angle: reticle below ball (dz > 0) lifts the ball higher;
    // reticle above ball (dz < 0) tops it downward into a grounder.
    final baseLaunchDeg = powerSwing ? 24.0 : 14.0;
    final verticalNorm = (dz / reticleRadius).clamp(-1.0, 1.0);
    final launchAngleDeg =
        (baseLaunchDeg + verticalNorm * 42.0).clamp(-25.0, 70.0);

    final minExitMph = powerSwing ? 50.0 : 45.0;
    final maxExitMph = powerSwing ? 112.0 : 96.0;
    final exitVelocityMph = minExitMph + (maxExitMph - minExitMph) * contactQuality;

    final isFoul = sprayAngleDeg.abs() > foulLineAngleDeg;

    // Convert (sprayAngleDeg, launchAngleDeg, exitVelocityMph) to world velocity.
    final sprayRad = sprayAngleDeg * math.pi / 180.0;
    final launchRad = launchAngleDeg * math.pi / 180.0;
    final speedFps = exitVelocityMph * mphToFps;
    final horizSpeed = speedFps * math.cos(launchRad);

    final battedVelocity = Vec3(
      horizSpeed * math.sin(sprayRad),
      horizSpeed * math.cos(sprayRad),
      speedFps * math.sin(launchRad),
    );

    ball.launch(
      position: Vec3(plateX, 0.0, plateZ),
      velocity: battedVelocity,
      spinAcceleration: Vec3.zero,
    );

    final result = SwingResult(
      contactMade: true,
      isFoul: isFoul,
      powerSwing: powerSwing,
      timingError: timingError,
      reticleDistance: reticleDistance,
      reticleContactQuality: reticleContactQuality,
      contactQuality: contactQuality,
      sprayAngleDeg: sprayAngleDeg,
      launchAngleDeg: launchAngleDeg,
      exitVelocityMph: exitVelocityMph,
    );
    _lastSwing = result;

    if (isFoul) {
      if (_strikes < 2) {
        _strikes++;
      }
      _lastEvent = PitchEvent.foulBall;
      _phase = AtBatPhase.deadBall;
    } else {
      _lastEvent = PitchEvent.fairContact;
      _outcome = AtBatOutcome.ballInPlay;
      _playElapsedTime = 0.0;
      _phase = AtBatPhase.ballInPlay;
    }

    return result;
  }

  /// Explicitly ends an active ball-in-play sequence (e.g., fielder caught or fielded it).
  void endPlay() {
    if (_phase == AtBatPhase.ballInPlay) {
      _phase = AtBatPhase.deadBall;
    }
  }

  /// Transitions from [AtBatPhase.deadBall] back to [AtBatPhase.selectingPitch].
  ///
  /// If the previous at-bat concluded (strikeout, walk, or ball in play),
  /// resets the ball/strike count for a fresh at-bat.
  void prepareNextPitch() {
    if (_phase != AtBatPhase.deadBall) {
      throw StateError(
        'Cannot prepare next pitch from phase $_phase; expected deadBall.',
      );
    }

    if (_outcome != AtBatOutcome.inProgress) {
      resetAtBat();
      return;
    }

    _activePitch = null;
    _pitchElapsedTime = 0.0;
    _playElapsedTime = 0.0;
    _phase = AtBatPhase.selectingPitch;
  }

  /// Resets the entire at-bat count, outcome, and phase to [AtBatPhase.selectingPitch].
  void resetAtBat() {
    _balls = 0;
    _strikes = 0;
    _outcome = AtBatOutcome.inProgress;
    _lastEvent = PitchEvent.none;
    _activePitch = null;
    _pitchElapsedTime = 0.0;
    _playElapsedTime = 0.0;
    _lastSwing = null;
    _phase = AtBatPhase.selectingPitch;
    ball.launch(position: Vec3.zero, velocity: Vec3.zero);
  }

  void _resolveTakenPitch(PitchTrajectorySolution pitch) {
    final inZone = strikeZone.contains(
      pitch.targetPosition.x,
      pitch.targetPosition.z,
    );
    if (inZone) {
      _recordStrike(PitchEvent.calledStrike);
    } else {
      _balls++;
      _lastEvent = PitchEvent.calledBall;
      if (_balls >= 4) {
        _outcome = AtBatOutcome.walk;
      }
    }
    _phase = AtBatPhase.deadBall;
  }

  void _recordStrike(PitchEvent event) {
    _strikes++;
    _lastEvent = event;
    if (_strikes >= 3) {
      _outcome = AtBatOutcome.strikeout;
    }
  }
}
