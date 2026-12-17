import 'dart:math' as math;

/// Stage of the 3-click MVP Baseball 2005 Pitch Meter.
enum PitchMeterStage {
  /// Waiting for Press 1 (pitcher is selecting pitch type & aiming target).
  idle,

  /// Press 1 pressed: meter bar is rising toward max power (`1.0`).
  risingPower,

  /// Press 2 pressed: power locked; needle is sweeping back down toward green accuracy zone.
  fallingAccuracy,

  /// Press 3 pressed (or needle ran past bottom): power & accuracy locked for delivery.
  locked,
}

/// Accuracy tier evaluated when stopping the falling needle on Press 3.
enum PitchMeterAccuracyZone {
  /// Crisp pinpoint release inside the green accuracy band.
  greenPerfect,

  /// Acceptable release in the yellow caution band (slight command drift).
  yellowOkay,

  /// Missed into the red danger zone (wild pitch or hanging meatball).
  redMiss,
}

/// Immutable result produced when the 3-click MVP Pitch Meter locks.
class PitchMeterResult {
  const PitchMeterResult({
    required this.power,
    required this.accuracyCursor,
    required this.accuracyOffset,
    required this.accuracyScore,
    required this.zone,
    required this.isHangingMeatball,
  });

  /// Locked power level (`0.0..1.0`) from Press 2 (drives pitch velocity & break).
  final double power;

  /// Final needle position (`0.0..1.0`) when stopped on Press 3.
  final double accuracyCursor;

  /// Signed offset from `greenCenter` (`< 0` = late/bottom red, `> 0` = early/top).
  final double accuracyOffset;

  /// Normalized accuracy score (`1.0` = dead-center green, `0.0` = extreme miss).
  final double accuracyScore;

  /// Discrete accuracy tier (green, yellow, or red miss).
  final PitchMeterAccuracyZone zone;

  /// `true` when a red-zone miss hangs right over the heart of the plate
  /// instead of sailing wild outside the zone.
  final bool isHangingMeatball;

  /// Velocity multiplier derived from locked power (`0.93x` soft .. `1.05x` max gas).
  double get speedMultiplier =>
      isHangingMeatball ? 0.94 : (0.93 + 0.12 * power.clamp(0.0, 1.0));

  /// Magnus break multiplier derived from locked power (`0.78x` .. `1.18x`,
  /// flattened to `0.55x` on a hanging meatball).
  double get breakMultiplier =>
      isHangingMeatball ? 0.55 : (0.78 + 0.40 * power.clamp(0.0, 1.0));

  /// Short arcade feedback label shown alongside the meter after Press 3.
  String get feedbackLabel => switch (zone) {
    PitchMeterAccuracyZone.greenPerfect => 'PERFECT!',
    PitchMeterAccuracyZone.yellowOkay => 'GOOD',
    PitchMeterAccuracyZone.redMiss =>
      isHangingMeatball ? 'MEATBALL!' : 'WILD PITCH!',
  };

  /// Computes the actual pitch crossing coordinate `(targetX, targetZ)` in feet
  /// after applying command drift or red-zone miss penalties.
  ({double targetX, double targetZ}) resolveTarget({
    required double aimedX,
    required double aimedZ,
    double zoneCenterZ = 2.5,
  }) {
    switch (zone) {
      case PitchMeterAccuracyZone.greenPerfect:
        // Pinpoint location with near-zero micro-jitter.
        return (
          targetX: (aimedX + accuracyOffset * 0.35).clamp(-1.8, 1.8),
          targetZ: (aimedZ + accuracyOffset * 0.25).clamp(0.7, 4.3),
        );

      case PitchMeterAccuracyZone.yellowOkay:
        // Slight miss off the corner.
        final dir = accuracyOffset >= 0.0 ? 1.0 : -1.0;
        final mag = accuracyOffset.abs();
        return (
          targetX: (aimedX + dir * (0.18 + mag * 1.1)).clamp(-2.0, 2.0),
          targetZ: (aimedZ - dir * (0.10 + mag * 0.7)).clamp(0.7, 4.3),
        );

      case PitchMeterAccuracyZone.redMiss:
        if (isHangingMeatball) {
          // Leaves a juicy hanger right down Broadway!
          return (
            targetX: aimedX * 0.20,
            targetZ: zoneCenterZ + (aimedZ - zoneCenterZ) * 0.20 + 0.15,
          );
        }
        // Yanks or sails a wild pitch well outside the zone.
        final xSign = aimedX >= 0.0 ? 1.0 : -1.0;
        final zMiss = accuracyOffset < 0.0 ? -1.15 : 1.05;
        return (
          targetX: (aimedX + xSign * 1.25).clamp(-2.4, 2.4),
          targetZ: (aimedZ + zMiss).clamp(0.55, 4.45),
        );
    }
  }
}

/// Pure-Dart state machine implementing the classic 3-click MVP Baseball 2005
/// Pitch Meter:
/// - **Press 1**: starts the needle rising up the power arc (`0.18 -> 1.0`).
/// - **Press 2**: locks pitch power (velocity & break) and sends the needle
///   sweeping back down toward the green accuracy zone (`0.18`).
/// - **Press 3**: stops the needle to evaluate Green (pinpoint), Yellow (slight
///   drift), or Red (wild pitch / hanging meatball).
class MvpPitchMeter {
  MvpPitchMeter({
    this.powerRiseRate = 1.28,
    this.accuracyFallRate = 1.12,
  });

  /// Center of the green pinpoint accuracy band along the `0.0..1.0` arc.
  static const double greenCenter = 0.18;

  /// Base half-width of the green pinpoint zone (tightens slightly with fatigue).
  static const double baseGreenHalfWidth = 0.055;

  /// Base half-width of the yellow caution zone around [greenCenter].
  static const double baseYellowHalfWidth = 0.125;

  /// Speed at which the power needle climbs (`units / sec`).
  final double powerRiseRate;

  /// Speed at which the accuracy needle sweeps back down (`units / sec`).
  final double accuracyFallRate;

  PitchMeterStage _stage = PitchMeterStage.idle;
  double _cursor = greenCenter;
  double _lockedPower = 0.0;
  double _greenHalfWidth = baseGreenHalfWidth;
  double _yellowHalfWidth = baseYellowHalfWidth;
  PitchMeterResult? _lastResult;

  PitchMeterStage get stage => _stage;
  double get cursor => _cursor;
  double get lockedPower => _lockedPower;
  double get greenHalfWidth => _greenHalfWidth;
  double get yellowHalfWidth => _yellowHalfWidth;
  PitchMeterResult? get lastResult => _lastResult;

  /// Lower bound of the active green accuracy band (`0..1`).
  double get greenMin => (greenCenter - _greenHalfWidth).clamp(0.0, 1.0);

  /// Upper bound of the active green accuracy band (`0..1`).
  double get greenMax => (greenCenter + _greenHalfWidth).clamp(0.0, 1.0);

  /// Lower bound of the active yellow caution band (`0..1`).
  double get yellowMin => (greenCenter - _yellowHalfWidth).clamp(0.0, 1.0);

  /// Upper bound of the active yellow caution band (`0..1`).
  double get yellowMax => (greenCenter + _yellowHalfWidth).clamp(0.0, 1.0);

  bool get isActive =>
      _stage == PitchMeterStage.risingPower ||
      _stage == PitchMeterStage.fallingAccuracy;

  /// Resets the meter back to [PitchMeterStage.idle] for the next pitch.
  void reset() {
    _stage = PitchMeterStage.idle;
    _cursor = greenCenter;
    _lockedPower = 0.0;
    _lastResult = null;
  }

  /// Handles a single MVP pitch-meter button press:
  /// - From `idle`: Press 1 starts rising power.
  /// - From `risingPower`: Press 2 locks power and begins downward accuracy sweep.
  /// - From `fallingAccuracy`: Press 3 locks accuracy and returns [PitchMeterResult].
  ///
  /// Returns the finalized [PitchMeterResult] on Press 3, or `null` on Press 1/2.
  PitchMeterResult? press({double fatigueTightenFactor = 1.0}) {
    final tighten = fatigueTightenFactor.clamp(0.55, 1.0);
    _greenHalfWidth = baseGreenHalfWidth * tighten;
    _yellowHalfWidth = baseYellowHalfWidth * tighten;

    switch (_stage) {
      case PitchMeterStage.idle:
        _stage = PitchMeterStage.risingPower;
        _cursor = greenCenter;
        _lockedPower = 0.0;
        _lastResult = null;
        return null;

      case PitchMeterStage.risingPower:
        _lockedPower = ((_cursor - greenCenter) / (1.0 - greenCenter)).clamp(
          0.08,
          1.0,
        );
        _stage = PitchMeterStage.fallingAccuracy;
        return null;

      case PitchMeterStage.fallingAccuracy:
        return _lockAccuracy();

      case PitchMeterStage.locked:
        return _lastResult;
    }
  }

  /// Advances the active needle by [dt] seconds (scaled by [speedMultiplier]
  /// for pitcher fatigue).
  ///
  /// Returns a [PitchMeterResult] if the falling needle runs past `0.0` and
  /// auto-locks as a red-zone miss; otherwise returns `null`.
  PitchMeterResult? update(double dt, {double speedMultiplier = 1.0}) {
    if (dt <= 0.0 || !isActive) {
      return null;
    }
    final speed = speedMultiplier.clamp(0.6, 2.0);

    if (_stage == PitchMeterStage.risingPower) {
      _cursor += dt * powerRiseRate * speed;
      if (_cursor >= 1.0) {
        // Auto-bounce at top of the meter at 100% power!
        _cursor = 1.0;
        _lockedPower = 1.0;
        _stage = PitchMeterStage.fallingAccuracy;
      }
      return null;
    }

    if (_stage == PitchMeterStage.fallingAccuracy) {
      _cursor -= dt * accuracyFallRate * speed;
      if (_cursor <= 0.0) {
        _cursor = 0.0;
        return _lockAccuracy();
      }
    }

    return null;
  }

  PitchMeterResult _lockAccuracy() {
    final offset = _cursor - greenCenter;
    final absOff = offset.abs();

    final PitchMeterAccuracyZone zone;
    if (absOff <= _greenHalfWidth) {
      zone = PitchMeterAccuracyZone.greenPerfect;
    } else if (absOff <= _yellowHalfWidth) {
      zone = PitchMeterAccuracyZone.yellowOkay;
    } else {
      zone = PitchMeterAccuracyZone.redMiss;
    }

    final accuracyScore =
        (1.0 - (absOff / math.max(0.01, _yellowHalfWidth * 1.8))).clamp(
          0.0,
          1.0,
        );

    // Late red miss (needle dropped below green into bottom red) = wild yank;
    // Early red miss (stopped too early above yellow) = hanging meatball!
    final isMeatball =
        zone == PitchMeterAccuracyZone.redMiss && offset > _yellowHalfWidth;

    final result = PitchMeterResult(
      power: _lockedPower,
      accuracyCursor: _cursor,
      accuracyOffset: offset,
      accuracyScore: accuracyScore,
      zone: zone,
      isHangingMeatball: isMeatball,
    );
    _lastResult = result;
    _stage = PitchMeterStage.locked;
    return result;
  }
}
