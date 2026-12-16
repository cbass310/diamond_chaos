import 'dart:math' as math;

import 'vec3.dart';

export 'vec3.dart';

/// Pure-Dart 3D baseball physics integrator.
///
/// Simulates 3D position (ft), velocity (ft/s), gravity (`-32.174` ft/s²),
/// 3D Magnus spin-break acceleration (ft/s²), and ground bounces at `z = 0`.
class BallPhysics {
  BallPhysics({
    this._position = Vec3.zero,
    this._velocity = Vec3.zero,
    this._spinAcceleration = Vec3.zero,
    this.restitution = 0.55,
    this.bounceHorizontalRetention = 0.78,
    this.rollingDeceleration = 18.0,
    this.minBounceSpeed = 2.0,
    this.stopSpeedThreshold = 0.25,
  });

  /// Standard gravitational acceleration in ft/s².
  static const double gravity = -32.174;

  /// Gravitational acceleration vector in ft/s².
  static const Vec3 gravityVector = Vec3(0.0, 0.0, gravity);

  /// Coefficient of restitution on vertical ground impact (0..1).
  final double restitution;

  /// Fraction of horizontal velocity preserved on each ground bounce (0..1).
  final double bounceHorizontalRetention;

  /// Horizontal deceleration while rolling along the ground (ft/s²).
  final double rollingDeceleration;

  /// Vertical rebound speed below which the ball stops bouncing and rolls (ft/s).
  final double minBounceSpeed;

  /// Horizontal speed below which a rolling ball comes to a full stop (ft/s).
  final double stopSpeedThreshold;

  Vec3 _position;
  Vec3 _velocity;
  Vec3 _spinAcceleration;
  int _bounceCount = 0;
  bool _isRolling = false;

  /// Current 3D ball position in feet.
  Vec3 get position => _position;

  /// Current 3D ball velocity in ft/s.
  Vec3 get velocity => _velocity;

  /// Active 3D Magnus spin-break acceleration in ft/s².
  Vec3 get spinAcceleration => _spinAcceleration;

  /// Number of times the ball has bounced on the ground since last launch/reset.
  int get bounceCount => _bounceCount;

  /// Whether the ball has settled onto the ground and is rolling/stopped.
  bool get isRolling => _isRolling;

  /// Whether the ball is resting stationary on the ground.
  bool get isAtRest =>
      _isRolling && _position.z == 0.0 && _velocity.length <= stopSpeedThreshold;

  /// Total acceleration currently acting on an airborne ball (gravity + Magnus).
  Vec3 get totalAirborneAcceleration => gravityVector + _spinAcceleration;

  /// Resets ball kinematics and launches with a new initial state.
  void launch({
    required Vec3 position,
    required Vec3 velocity,
    Vec3 spinAcceleration = Vec3.zero,
  }) {
    _position = Vec3(position.x, position.y, math.max(0.0, position.z));
    _velocity = velocity;
    _spinAcceleration = spinAcceleration;
    _bounceCount = 0;
    _isRolling = _position.z == 0.0 &&
        _velocity.z <= 0.0 &&
        (gravity + _spinAcceleration.z) <= 0.0;
    if (_isRolling) {
      _velocity = Vec3(_velocity.x, _velocity.y, 0.0);
      _spinAcceleration = Vec3.zero;
    }
  }

  /// Advances the ball simulation by [dt] seconds.
  ///
  /// Uses exact constant-acceleration kinematics between ground contacts so
  /// airborne trajectories are independent of time-step size.
  void step(double dt) {
    if (dt < 0.0) {
      throw ArgumentError.value(dt, 'dt', 'Time step must be non-negative.');
    }
    if (dt == 0.0) {
      return;
    }

    var remaining = dt;
    const maxSubsteps = 16;

    for (var i = 0; i < maxSubsteps && remaining > 1e-9; i++) {
      if (_isRolling) {
        _stepRolling(remaining);
        return;
      }

      final accel = totalAirborneAcceleration;
      final hitTime = _solveGroundImpactTime(
        z0: _position.z,
        vz0: _velocity.z,
        az: accel.z,
        maxDt: remaining,
      );

      if (hitTime == null) {
        // Pure airborne step — exact under constant acceleration.
        _position =
            _position + _velocity * remaining + accel * (0.5 * remaining * remaining);
        _velocity = _velocity + accel * remaining;
        if (_position.z < 0.0) {
          _position = Vec3(_position.x, _position.y, 0.0);
        }
        return;
      }

      // Advance to the exact instant of ground impact.
      final impactPos =
          _position + _velocity * hitTime + accel * (0.5 * hitTime * hitTime);
      final impactVel = _velocity + accel * hitTime;

      _position = Vec3(impactPos.x, impactPos.y, 0.0);
      _bounceCount++;

      // Ground contact dissipates aerodynamic Magnus spin.
      _spinAcceleration = Vec3.zero;

      final reboundVz = -impactVel.z * restitution;
      final postVx = impactVel.x * bounceHorizontalRetention;
      final postVy = impactVel.y * bounceHorizontalRetention;

      if (reboundVz < minBounceSpeed) {
        _velocity = Vec3(postVx, postVy, 0.0);
        _isRolling = true;
      } else {
        _velocity = Vec3(postVx, postVy, reboundVz);
      }

      remaining -= hitTime;
    }
  }

  void _stepRolling(double dt) {
    final horizSpeed = _velocity.horizontalLength;
    if (horizSpeed <= stopSpeedThreshold) {
      _velocity = Vec3.zero;
      _position = Vec3(_position.x, _position.y, 0.0);
      return;
    }

    final stopTime = horizSpeed / rollingDeceleration;
    final activeDt = math.min(dt, stopTime);
    final dirX = _velocity.x / horizSpeed;
    final dirY = _velocity.y / horizSpeed;

    final displacement =
        horizSpeed * activeDt - 0.5 * rollingDeceleration * activeDt * activeDt;
    final newSpeed = math.max(0.0, horizSpeed - rollingDeceleration * activeDt);

    _position = Vec3(
      _position.x + dirX * displacement,
      _position.y + dirY * displacement,
      0.0,
    );

    if (newSpeed <= stopSpeedThreshold) {
      _velocity = Vec3.zero;
    } else {
      _velocity = Vec3(dirX * newSpeed, dirY * newSpeed, 0.0);
    }
  }

  /// Solves for the earliest impact time `t` in `[0, maxDt]` where
  /// `z0 + vz0 * t + 0.5 * az * t^2 == 0` with downward arrival (`vz(t) <= 0`).
  static double? _solveGroundImpactTime({
    required double z0,
    required double vz0,
    required double az,
    required double maxDt,
  }) {
    const eps = 1e-9;

    // Already on ground and moving downward (or stationary under downward accel).
    if (z0 <= eps) {
      if (vz0 < -eps || (vz0 <= eps && az < 0.0)) {
        return 0.0;
      }
      // Launching upward from z = 0: check if it returns to z = 0 within maxDt.
      if (az < 0.0) {
        final tReturn = -2.0 * vz0 / az;
        if (tReturn > eps && tReturn <= maxDt) {
          return tReturn;
        }
      }
      return null;
    }

    // Linear case (zero vertical acceleration).
    if (az.abs() < eps) {
      if (vz0 >= 0.0) {
        return null;
      }
      final t = -z0 / vz0;
      return (t >= 0.0 && t <= maxDt) ? t : null;
    }

    // Quadratic: 0.5 * az * t^2 + vz0 * t + z0 = 0
    final a = 0.5 * az;
    final b = vz0;
    final c = z0;
    final discriminant = b * b - 4.0 * a * c;
    if (discriminant < 0.0) {
      return null;
    }

    final sqrtD = math.sqrt(discriminant);
    final t1 = (-b - sqrtD) / (2.0 * a);
    final t2 = (-b + sqrtD) / (2.0 * a);

    double? best;
    for (final t in [t1, t2]) {
      if (t >= 0.0 && t <= maxDt) {
        final vzAtT = vz0 + az * t;
        if (vzAtT <= eps) {
          if (best == null || t < best) {
            best = t;
          }
        }
      }
    }
    return best;
  }
}
