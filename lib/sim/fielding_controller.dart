import 'dart:math' as math;

import 'ball_physics.dart';

export 'ball_physics.dart';

/// Standard 7 defensive fielding positions (excluding pitcher and catcher).
enum FielderPosition {
  firstBase(label: '1B', defaultPosition: Vec3(55.0, 82.0, 0.0), runSpeedFps: 24.5),
  secondBase(label: '2B', defaultPosition: Vec3(28.0, 122.0, 0.0), runSpeedFps: 26.5),
  shortstop(label: 'SS', defaultPosition: Vec3(-28.0, 122.0, 0.0), runSpeedFps: 27.5),
  thirdBase(label: '3B', defaultPosition: Vec3(-55.0, 82.0, 0.0), runSpeedFps: 25.5),
  leftField(label: 'LF', defaultPosition: Vec3(-135.0, 240.0, 0.0), runSpeedFps: 28.0),
  centerField(label: 'CF', defaultPosition: Vec3(0.0, 295.0, 0.0), runSpeedFps: 29.0),
  rightField(label: 'RF', defaultPosition: Vec3(135.0, 240.0, 0.0), runSpeedFps: 28.0);

  const FielderPosition({
    required this.label,
    required this.defaultPosition,
    required this.runSpeedFps,
  });

  /// Short broadcast label (1B, 2B, SS, 3B, LF, CF, RF).
  final String label;

  /// Standard starting defensive position in world feet.
  final Vec3 defaultPosition;

  /// Sprint speed in feet per second.
  final double runSpeedFps;
}

/// Animation / behavioral state of an individual fielder.
enum FielderActionState {
  idle,
  pursuing,
  holdingBall,
  throwing,
  coveringBase,
}

/// Mutable runtime state for a single defensive fielder in 3D world feet.
class FielderState {
  FielderState({
    required this.position,
    Vec3? currentPosition,
    this.actionState = FielderActionState.idle,
    double? runSpeedFps,
  }) : homePosition = position.defaultPosition,
       currentPosition = currentPosition ?? position.defaultPosition,
       runSpeedFps = runSpeedFps ?? position.runSpeedFps;

  final FielderPosition position;
  final Vec3 homePosition;
  Vec3 currentPosition;
  FielderActionState actionState;
  final double runSpeedFps;

  /// Cumulative animation clock (seconds) for sprite run/throw cycles.
  double animTime = 0.0;

  /// Horizontal facing angle in radians (`0` = facing home plate `-y`).
  double facingX = 0.0;

  void reset() {
    currentPosition = homePosition;
    actionState = FielderActionState.idle;
    animTime = 0.0;
    facingX = 0.0;
  }
}

/// High-level lifecycle phase of a defensive play in [FieldingController].
enum FieldingPhase {
  idle,
  trackingBall,
  chargingThrow,
  throwInFlight,
  playResolved,
}

/// Result tier of the MVP Hold-to-Throw Accuracy Meter (`0.0..1.0`).
enum ThrowQuality {
  /// Released too early (`< greenZoneMin`): weak lob / underthrow.
  underthrow,

  /// Released inside `[greenZoneMin, greenZoneMax]`: crisp laser to 1st base.
  greenLaser,

  /// Held too long (`> greenZoneMax`): wild overthrow sailing past 1st base.
  overthrow,
}

/// Defensive play outcome resolved by [FieldingController].
enum FieldingOutcome {
  none,
  flyOut,
  groundOut,
  baseHit,
  overthrowError,
}

/// Pure-Dart defensive fielding controller managing 7 fielders (`1B`, `2B`, `SS`,
/// `3B`, `LF`, `CF`, `RF`), optional `assistedFielding` interception routing,
/// a batter-runner sprinting to 1st base, and an MVP Hold-to-Throw Accuracy Meter.
class FieldingController {
  FieldingController({
    this.assistedFielding = true,
    this.fieldingReachFt = 7.0,
    this.maxCatchHeightFt = 8.5,
    this.runnerSpeedFps = 25.5,
    this.throwChargeRate = 1.15,
  }) : _fielders = {
         for (final pos in FielderPosition.values) pos: FielderState(position: pos),
       };

  /// Exact 1st-base bag coordinate in world feet (`90 / sqrt(2)`).
  static const Vec3 firstBaseBag = Vec3(63.63961030678928, 63.63961030678928, 0.0);

  /// Distance from home plate to 1st base in feet.
  static const double basePathLengthFt = 90.0;

  /// Lower bound of the crisp green laser zone on the Hold-to-Throw meter.
  static const double greenZoneMin = 0.55;

  /// Upper bound of the crisp green laser zone on the Hold-to-Throw meter.
  static const double greenZoneMax = 0.80;

  /// Horizontal throw speed (ft/s) for a weak underthrow.
  static const double underthrowSpeedFps = 44.0;

  /// Horizontal throw speed (ft/s) for a crisp green-zone laser.
  static const double greenLaserSpeedFps = 128.0;

  /// Horizontal throw speed (ft/s) for a wild red-zone overthrow.
  static const double overthrowSpeedFps = 132.0;

  /// Whether the nearest fielder automatically routes to intercept balls in play.
  bool assistedFielding;

  /// Horizontal interception reach around a fielder in feet.
  final double fieldingReachFt;

  /// Maximum vertical ball height a fielder can glove/catch in feet.
  final double maxCatchHeightFt;

  /// Simulated batter-runner sprint speed to 1st base in ft/s.
  final double runnerSpeedFps;

  /// Charge rate of the Hold-to-Throw meter (units per second from `0.0` to `1.0`).
  final double throwChargeRate;

  final Map<FielderPosition, FielderState> _fielders;

  FieldingPhase _phase = FieldingPhase.idle;
  FieldingOutcome _outcome = FieldingOutcome.none;
  FielderPosition? _activeFielder;
  FielderPosition? _ballHolder;

  double _playElapsed = 0.0;
  double _runnerDistanceFt = 0.0;
  bool _runnerReachedFirst = false;

  bool _isChargingThrow = false;
  double _throwMeterValue = 0.0;
  ThrowQuality? _lastThrowQuality;
  double _throwElapsed = 0.0;
  double _throwFlightTime = 0.0;

  FieldingPhase get phase => _phase;
  FieldingOutcome get outcome => _outcome;
  FielderPosition? get activeFielder => _activeFielder;
  FielderPosition? get ballHolder => _ballHolder;

  bool get isChargingThrow => _isChargingThrow;
  double get throwMeterValue => _throwMeterValue;
  ThrowQuality? get lastThrowQuality => _lastThrowQuality;

  /// Batter-runner progress from home plate (`0.0`) to 1st base (`1.0`).
  double get runnerProgress =>
      (_runnerDistanceFt / basePathLengthFt).clamp(0.0, 1.0);

  bool get runnerReachedFirst => _runnerReachedFirst;

  /// Current 3D world position (feet) of the sprinting batter-runner.
  Vec3 get runnerPosition => firstBaseBag * runnerProgress;

  /// Read-only list of all 7 fielders.
  List<FielderState> get fielders => List.unmodifiable(_fielders.values);

  /// Retrieves a specific fielder's mutable state by defensive [position].
  FielderState fielderAt(FielderPosition position) => _fielders[position]!;

  /// Classifies a Hold-to-Throw meter value (`0.0..1.0`) into its accuracy tier.
  static ThrowQuality evaluateThrowMeter(double meterValue) {
    final v = meterValue.clamp(0.0, 1.0);
    if (v < greenZoneMin) {
      return ThrowQuality.underthrow;
    }
    if (v <= greenZoneMax) {
      return ThrowQuality.greenLaser;
    }
    return ThrowQuality.overthrow;
  }

  /// Resets all 7 fielders, the batter-runner, and throw meter to idle.
  void reset() {
    for (final f in _fielders.values) {
      f.reset();
    }
    _phase = FieldingPhase.idle;
    _outcome = FieldingOutcome.none;
    _activeFielder = null;
    _ballHolder = null;
    _playElapsed = 0.0;
    _runnerDistanceFt = 0.0;
    _runnerReachedFirst = false;
    _isChargingThrow = false;
    _throwMeterValue = 0.0;
    _lastThrowQuality = null;
    _throwElapsed = 0.0;
    _throwFlightTime = 0.0;
  }

  /// Starts a defensive fielding play when a fair ball enters play.
  void startPlay(BallPhysics ball) {
    reset();
    _phase = FieldingPhase.trackingBall;
    _activeFielder = _findNearestFielder(ball.position);
  }

  /// Manually moves the active (nearest) fielder when `assistedFielding` is `false`.
  void moveActiveFielder(double dxFt, double dyFt) {
    if (_phase != FieldingPhase.trackingBall) {
      return;
    }
    final posKey = _activeFielder ?? FielderPosition.shortstop;
    final fielder = _fielders[posKey]!;
    final nextX = (fielder.currentPosition.x + dxFt).clamp(-260.0, 260.0);
    final nextY = (fielder.currentPosition.y + dyFt).clamp(10.0, 390.0);
    fielder.currentPosition = Vec3(nextX, nextY, 0.0);
    fielder.actionState = FielderActionState.pursuing;
    fielder.facingX = dxFt;
  }

  /// Begins charging the MVP Hold-to-Throw Accuracy Meter from `0.0`.
  void beginThrowCharge() {
    if (_phase != FieldingPhase.chargingThrow || _isChargingThrow) {
      return;
    }
    _isChargingThrow = true;
    _throwMeterValue = 0.0;
  }

  /// Releases the Hold-to-Throw meter at its current charge value and fires
  /// the ball toward 1st base.
  ///
  /// Optional [overrideMeterValue] allows deterministic testing of specific
  /// meter zones (`underthrow`, `greenLaser`, `overthrow`).
  ThrowQuality? releaseThrow(
    BallPhysics ball, {
    double? overrideMeterValue,
  }) {
    if (_phase != FieldingPhase.chargingThrow) {
      return null;
    }

    if (overrideMeterValue != null) {
      _throwMeterValue = overrideMeterValue.clamp(0.0, 1.0);
    }

    final quality = evaluateThrowMeter(_throwMeterValue);
    _lastThrowQuality = quality;
    _isChargingThrow = false;

    final holderKey = _ballHolder ?? FielderPosition.shortstop;
    final holder = _fielders[holderKey]!;
    holder.actionState = FielderActionState.throwing;
    holder.animTime = 0.0;

    final startPos = Vec3(
      holder.currentPosition.x,
      holder.currentPosition.y,
      5.5,
    );

    final Vec3 targetPos;
    final double throwSpeed;
    switch (quality) {
      case ThrowQuality.underthrow:
        // Weak lob arriving short/low near 1st base.
        targetPos = Vec3(firstBaseBag.x - 4.0, firstBaseBag.y + 4.0, 1.2);
        throwSpeed = underthrowSpeedFps;
      case ThrowQuality.greenLaser:
        // Crisp chest-high laser directly to 1st base bag.
        targetPos = Vec3(firstBaseBag.x, firstBaseBag.y, 4.2);
        throwSpeed = greenLaserSpeedFps;
      case ThrowQuality.overthrow:
        // Wild throw sailing high and wide past 1st base into foul territory.
        targetPos = Vec3(firstBaseBag.x + 22.0, firstBaseBag.y - 12.0, 9.5);
        throwSpeed = overthrowSpeedFps;
    }

    final dp = targetPos - startPos;
    final horizDist = math.max(1.0, dp.horizontalLength);
    final flightTime = horizDist / throwSpeed;
    _throwFlightTime = flightTime;
    _throwElapsed = 0.0;

    // Exact parabolic launch velocity so BallPhysics lands cleanly on targetPos.
    final vx = dp.x / flightTime;
    final vy = dp.y / flightTime;
    final vz = (dp.z - 0.5 * BallPhysics.gravity * flightTime * flightTime) / flightTime;

    ball.launch(
      position: startPos,
      velocity: Vec3(vx, vy, vz),
      spinAcceleration: Vec3.zero,
    );

    _phase = FieldingPhase.throwInFlight;
    return quality;
  }

  /// Advances fielding pursuit, interception, runner sprint, throw meter charge,
  /// and throw flight by [dt] seconds.
  ///
  /// Note: During [FieldingPhase.throwInFlight], this method steps [ball] so
  /// throw trajectories animate smoothly in 3D. During [FieldingPhase.trackingBall],
  /// callers (such as [AtBatController]) continue stepping the batted [ball].
  void update(double dt, BallPhysics ball) {
    if (dt < 0.0) {
      throw ArgumentError.value(dt, 'dt', 'Time step must be non-negative.');
    }
    if (dt == 0.0 ||
        _phase == FieldingPhase.idle ||
        _phase == FieldingPhase.playResolved) {
      return;
    }

    _playElapsed += dt;

    // Advance batter-runner sprinting down the 1st-base line.
    if (!_runnerReachedFirst) {
      _runnerDistanceFt += runnerSpeedFps * dt;
      if (_runnerDistanceFt >= basePathLengthFt) {
        _runnerDistanceFt = basePathLengthFt;
        _runnerReachedFirst = true;
      }
    }

    // Advance animation clocks on all fielders.
    for (final f in _fielders.values) {
      f.animTime += dt;
    }

    switch (_phase) {
      case FieldingPhase.idle:
      case FieldingPhase.playResolved:
        return;

      case FieldingPhase.trackingBall:
        _updateTrackingBall(dt, ball);

      case FieldingPhase.chargingThrow:
        _coverFirstBaseIfNeeded(dt);
        if (_isChargingThrow) {
          _throwMeterValue =
              (_throwMeterValue + dt * throwChargeRate).clamp(0.0, 1.0);
          if (_throwMeterValue >= 1.0) {
            // Held all the way into red max -> auto wild overthrow!
            releaseThrow(ball);
          }
        }

      case FieldingPhase.throwInFlight:
        _coverFirstBaseIfNeeded(dt);
        ball.step(dt);
        _throwElapsed += dt;

        if (_throwElapsed >= _throwFlightTime) {
          _resolveThrowArrival(ball);
        }
    }
  }

  void _updateTrackingBall(double dt, BallPhysics ball) {
    final target = _computeInterceptTarget(ball);
    final nearest = _findNearestFielder(target);
    _activeFielder = nearest;

    if (assistedFielding) {
      for (final f in _fielders.values) {
        if (f.position == nearest) {
          f.actionState = FielderActionState.pursuing;
          _moveFielderToward(f, target, dt);
        } else if (f.position == FielderPosition.firstBase) {
          _moveFielderToward(
            f,
            firstBaseBag,
            dt,
            stateWhenMoving: FielderActionState.coveringBase,
          );
        } else {
          f.actionState = FielderActionState.idle;
        }
      }
    } else {
      _coverFirstBaseIfNeeded(dt);
    }

    // Brief grace window right off the bat before checking interception.
    if (_playElapsed < 0.10) {
      return;
    }

    // Check if any fielder is within reach and catch height of the ball.
    final ballPos = ball.position;
    if (ballPos.z > maxCatchHeightFt) {
      return;
    }

    FielderState? interceptor;
    var bestDist = double.infinity;
    for (final f in _fielders.values) {
      final dx = ballPos.x - f.currentPosition.x;
      final dy = ballPos.y - f.currentPosition.y;
      final dist = math.sqrt(dx * dx + dy * dy);
      if (dist <= fieldingReachFt && dist < bestDist) {
        bestDist = dist;
        interceptor = f;
      }
    }

    if (interceptor == null) {
      return;
    }

    _ballHolder = interceptor.position;
    _activeFielder = interceptor.position;

    // Catch on the fly -> instant Fly Out!
    if (ball.bounceCount == 0 && ballPos.y > 25.0) {
      interceptor.actionState = FielderActionState.holdingBall;
      ball.launch(
        position: Vec3(
          interceptor.currentPosition.x,
          interceptor.currentPosition.y,
          4.5,
        ),
        velocity: Vec3.zero,
      );
      _outcome = FieldingOutcome.flyOut;
      _phase = FieldingPhase.playResolved;
      return;
    }

    // Ground/bounced ball scooped!
    interceptor.actionState = FielderActionState.holdingBall;
    ball.launch(
      position: Vec3(
        interceptor.currentPosition.x,
        interceptor.currentPosition.y,
        3.5,
      ),
      velocity: Vec3.zero,
    );

    // If 1B fields right next to the bag before the runner arrives -> unassisted out!
    final distToFirst = interceptor.currentPosition.distanceTo(firstBaseBag);
    if (interceptor.position == FielderPosition.firstBase &&
        distToFirst <= 10.0 &&
        !_runnerReachedFirst) {
      _outcome = FieldingOutcome.groundOut;
      _phase = FieldingPhase.playResolved;
      return;
    }

    // Otherwise open the MVP Hold-to-Throw Accuracy Meter!
    _phase = FieldingPhase.chargingThrow;
    _isChargingThrow = false;
    _throwMeterValue = 0.0;
    _lastThrowQuality = null;
  }

  void _resolveThrowArrival(BallPhysics ball) {
    if (_lastThrowQuality == ThrowQuality.overthrow) {
      _outcome = FieldingOutcome.overthrowError;
      _phase = FieldingPhase.playResolved;
      return;
    }

    // Ball arrives cleanly at 1st base glove!
    ball.launch(
      position: Vec3(firstBaseBag.x, firstBaseBag.y, 4.0),
      velocity: Vec3.zero,
    );

    final firstBaseman = _fielders[FielderPosition.firstBase]!;
    firstBaseman.actionState = FielderActionState.holdingBall;
    _ballHolder = FielderPosition.firstBase;

    _outcome = _runnerReachedFirst
        ? FieldingOutcome.baseHit
        : FieldingOutcome.groundOut;
    _phase = FieldingPhase.playResolved;
  }

  void _coverFirstBaseIfNeeded(double dt) {
    if (_ballHolder == FielderPosition.firstBase ||
        _activeFielder == FielderPosition.firstBase) {
      return;
    }
    final firstBaseman = _fielders[FielderPosition.firstBase]!;
    _moveFielderToward(
      firstBaseman,
      firstBaseBag,
      dt,
      stateWhenMoving: FielderActionState.coveringBase,
    );
  }

  Vec3 _computeInterceptTarget(BallPhysics ball) {
    final pos = ball.position;
    final vel = ball.velocity;

    // For high airborne fly balls, route directly to predicted landing point.
    if (ball.bounceCount == 0 && pos.z > 1.0) {
      final a = 0.5 * BallPhysics.gravity;
      final b = vel.z;
      final c = pos.z;
      final disc = b * b - 4.0 * a * c;
      if (disc >= 0.0) {
        final tLand = ((-b - math.sqrt(disc)) / (2.0 * a)).clamp(0.0, 4.5);
        return Vec3(
          (pos.x + vel.x * tLand).clamp(-260.0, 260.0),
          (pos.y + vel.y * tLand).clamp(15.0, 395.0),
          0.0,
        );
      }
    }

    // For grounders / bounced balls, aim slightly ahead of ball unless close.
    final leadTime = vel.horizontalLength > 20.0 ? 0.12 : 0.0;
    return Vec3(
      (pos.x + vel.x * leadTime).clamp(-260.0, 260.0),
      (pos.y + vel.y * leadTime).clamp(10.0, 395.0),
      0.0,
    );
  }

  FielderPosition _findNearestFielder(Vec3 target) {
    var bestPos = FielderPosition.shortstop;
    var bestDistSq = double.infinity;

    for (final f in _fielders.values) {
      final dx = target.x - f.currentPosition.x;
      final dy = target.y - f.currentPosition.y;
      final dSq = dx * dx + dy * dy;
      if (dSq < bestDistSq) {
        bestDistSq = dSq;
        bestPos = f.position;
      }
    }
    return bestPos;
  }

  void _moveFielderToward(
    FielderState fielder,
    Vec3 target,
    double dt, {
    FielderActionState? stateWhenMoving,
  }) {
    final dx = target.x - fielder.currentPosition.x;
    final dy = target.y - fielder.currentPosition.y;
    final dist = math.sqrt(dx * dx + dy * dy);
    if (dist <= 0.25) {
      fielder.currentPosition = Vec3(target.x, target.y, 0.0);
      if (stateWhenMoving != null) {
        fielder.actionState = FielderActionState.idle;
      }
      return;
    }

    final maxStep = fielder.runSpeedFps * dt;
    final step = math.min(dist, maxStep);
    final nx = dx / dist;
    final ny = dy / dist;

    fielder.currentPosition = Vec3(
      fielder.currentPosition.x + nx * step,
      fielder.currentPosition.y + ny * step,
      0.0,
    );
    fielder.facingX = nx;
    if (stateWhenMoving != null) {
      fielder.actionState = stateWhenMoving;
    }
  }
}
