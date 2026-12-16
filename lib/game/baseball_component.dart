import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:diamond_chaos/sim/ball_physics.dart';
import 'package:flame/components.dart';

import 'field_projection.dart';

/// Renders the 3D baseball at `(x, y, z)` and its perspective ground shadow
/// oval at `(x, y, 0)` using [FieldProjection] and [BallPhysics].
///
/// The ground shadow dynamically scales down and fades out as the ball's
/// elevation `z` increases above the field surface.
class BaseballComponent extends Component {
  BaseballComponent({
    required this.projection,
    required this.ball,
    this.isVisibleCallback,
    super.priority = 20,
  });

  /// Shared behind-the-catcher 2.5D projection.
  final FieldProjection projection;

  /// Pure-Dart ball physics state to visualize.
  final BallPhysics ball;

  /// Optional visibility predicate (defaults to visible whenever true or null).
  final bool Function()? isVisibleCallback;

  final List<Vec3> _trail = <Vec3>[];
  static const int _maxTrailLength = 8;

  double _spinPhase = 0.0;

  /// Returns `true` when the ball and its shadow should be drawn.
  bool get isVisible => isVisibleCallback?.call() ?? true;

  /// Clears any motion trail points (call when starting a new pitch or play).
  void clearTrail() {
    _trail.clear();
  }

  /// Dynamic shadow radius multiplier as a function of height [z] in feet.
  ///
  /// At `z = 0`, returns `1.0`; shrinks smoothly toward `0.32` at high altitude.
  static double shadowScaleForHeight(double z) {
    final clampedZ = math.max(0.0, z);
    return (1.0 / (1.0 + clampedZ * 0.035)).clamp(0.32, 1.0);
  }

  /// Dynamic shadow opacity (`0..1`) as a function of height [z] in feet.
  ///
  /// Strongest near the turf (`0.52` at `z = 0`) and fades smoothly toward
  /// `0.08` on high pop-ups and home runs.
  static double shadowAlphaForHeight(double z) {
    final clampedZ = math.max(0.0, z);
    return (0.52 / (1.0 + clampedZ * 0.06)).clamp(0.08, 0.52);
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (!isVisible) {
      _trail.clear();
      return;
    }

    final speed = ball.velocity.length;
    if (speed > 2.0) {
      _spinPhase += dt * (12.0 + ball.spinAcceleration.length * 0.6);
      _trail.add(ball.position);
      if (_trail.length > _maxTrailLength) {
        _trail.removeAt(0);
      }
    } else if (_trail.isNotEmpty) {
      _trail.removeAt(0);
    }
  }

  @override
  void render(ui.Canvas canvas) {
    if (!isVisible) {
      return;
    }

    final pos = ball.position;
    if (!projection.isInFrontOfCamera(pos.y)) {
      return;
    }

    final scale = projection.scaleAt(pos.y);
    final ballRadius = (0.28 * scale).clamp(2.4, 15.0);

    // 1. Ground shadow oval projected at (x, y, 0), scaling & fading with z.
    final shadowCenter = projection.projectOffset(pos.x, pos.y, 0.0);
    final shadowScale = shadowScaleForHeight(pos.z);
    final shadowAlpha = shadowAlphaForHeight(pos.z);
    final shadowRx = math.max(2.0, ballRadius * 1.35 * shadowScale);
    final shadowRy = math.max(1.0, ballRadius * 0.48 * shadowScale);

    canvas.drawOval(
      ui.Rect.fromCenter(
        center: shadowCenter,
        width: shadowRx * 2.0,
        height: shadowRy * 2.0,
      ),
      ui.Paint()
        ..color = ui.Color.from(
          alpha: shadowAlpha,
          red: 0.04,
          green: 0.08,
          blue: 0.05,
        ),
    );

    // 2. Retro speed trail behind moving ball.
    if (_trail.length >= 2) {
      for (var i = 0; i < _trail.length - 1; i++) {
        final tPos = _trail[i];
        if (!projection.isInFrontOfCamera(tPos.y)) {
          continue;
        }
        final frac = (i + 1) / _trail.length;
        final tScale = projection.scaleAt(tPos.y);
        final tRadius = (0.22 * tScale * frac).clamp(1.2, ballRadius * 0.85);
        final center = projection.projectVec3Offset(tPos);
        canvas.drawCircle(
          center,
          tRadius,
          ui.Paint()
            ..color = ui.Color.from(
              alpha: 0.28 * frac,
              red: 1.0,
              green: 0.98,
              blue: 0.88,
            ),
        );
      }
    }

    // 3. Baseball body at (x, y, z) with crisp outline, shading, and red seams.
    final ballCenter = projection.projectVec3Offset(pos);

    // Dark retro outline.
    canvas.drawCircle(
      ballCenter,
      ballRadius + 1.0,
      ui.Paint()..color = const ui.Color(0xFF1A1E28),
    );

    // Bright pearl-white baseball fill.
    canvas.drawCircle(
      ballCenter,
      ballRadius,
      ui.Paint()..color = const ui.Color(0xFFFAF9F2),
    );

    // Subtle underside shading for 3D depth.
    if (ballRadius >= 4.0) {
      canvas.drawArc(
        ui.Rect.fromCircle(center: ballCenter, radius: ballRadius * 0.92),
        0.15,
        math.pi - 0.3,
        false,
        ui.Paint()
          ..color = const ui.Color(0x448B95A5)
          ..style = ui.PaintingStyle.stroke
          ..strokeWidth = math.max(1.0, ballRadius * 0.2),
      );

      // Rotating classic red seams.
      final seamPaint = ui.Paint()
        ..color = const ui.Color(0xFFD92B2B)
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = math.max(1.0, ballRadius * 0.14);
      final seamOffset = math.sin(_spinPhase) * ballRadius * 0.25;
      canvas.drawArc(
        ui.Rect.fromCircle(
          center: ui.Offset(ballCenter.dx - ballRadius * 0.45 + seamOffset, ballCenter.dy),
          radius: ballRadius * 0.65,
        ),
        -0.75,
        1.5,
        false,
        seamPaint,
      );
      canvas.drawArc(
        ui.Rect.fromCircle(
          center: ui.Offset(ballCenter.dx + ballRadius * 0.45 + seamOffset, ballCenter.dy),
          radius: ballRadius * 0.65,
        ),
        math.pi - 0.75,
        1.5,
        false,
        seamPaint,
      );
    }
  }
}
