import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:diamond_chaos/sim/at_bat_controller.dart';
import 'package:flame/components.dart';

import 'field_projection.dart';

/// Renders the 3D shaded 32-bit-style baseball at `(x, y, z)`, its dynamic
/// height-scaled ground shadow oval at `(x, y, 0)`, and a bright, unmistakable
/// on-ball Hitter's Eye color flash/glow during the batter's vision window
/// (`Red = 4-Seam`, `Blue = Curve`, `Yellow = Slider`, `Green = Changeup`).
class BaseballComponent extends Component {
  BaseballComponent({
    required this.projection,
    required this.ball,
    this.isVisibleCallback,
    this.hittersEyeCallback,
    super.priority = 20,
  });

  /// Shared behind-the-catcher 2.5D projection.
  final FieldProjection projection;

  /// Pure-Dart ball physics state to visualize.
  final BallPhysics ball;

  /// Optional visibility predicate (defaults to visible whenever true or null).
  final bool Function()? isVisibleCallback;

  /// Optional callback supplying active Hitter's Eye pitch-tell state.
  final HittersEyeState Function()? hittersEyeCallback;

  final List<Vec3> _trail = <Vec3>[];
  static const int _maxTrailLength = 12;

  double _spinPhase = 0.0;

  /// Returns `true` when the ball and its shadow should be drawn.
  bool get isVisible => isVisibleCallback?.call() ?? true;

  /// Clears any motion trail points (call when starting a new pitch or play).
  void clearTrail() {
    _trail.clear();
  }

  /// Dynamic shadow radius multiplier as a function of height [z] in feet.
  static double shadowScaleForHeight(double z) {
    final clampedZ = math.max(0.0, z);
    return (1.0 / (1.0 + clampedZ * 0.035)).clamp(0.32, 1.0);
  }

  /// Dynamic shadow opacity (`0..1`) as a function of height [z] in feet.
  static double shadowAlphaForHeight(double z) {
    final clampedZ = math.max(0.0, z);
    return (0.52 / (1.0 + clampedZ * 0.06)).clamp(0.08, 0.52);
  }

  /// Maps pure-Dart [HittersEyeColor] categories to bright arcade flash colors.
  static ui.Color colorForHittersEye(HittersEyeColor category) =>
      switch (category) {
        HittersEyeColor.red => const ui.Color(0xFFFF2B2B),
        HittersEyeColor.blue => const ui.Color(0xFF1EB6FF),
        HittersEyeColor.yellow => const ui.Color(0xFFFFE524),
        HittersEyeColor.green => const ui.Color(0xFF1EFF6B),
      };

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
    final ballRadius = (0.28 * scale).clamp(2.6, 16.0);

    final eye = hittersEyeCallback?.call() ?? HittersEyeState.hidden;
    final ui.Color? eyeColor = (eye.isVisible && eye.color != null)
        ? colorForHittersEye(eye.color!)
        : null;

    // 1. Ground shadow oval projected at (x, y, 0), scaling & fading with z.
    final shadowCenter = projection.projectOffset(pos.x, pos.y, 0.0);
    final shadowScale = shadowScaleForHeight(pos.z);
    final shadowAlpha = shadowAlphaForHeight(pos.z);
    final shadowRx = math.max(2.0, ballRadius * 1.38 * shadowScale);
    final shadowRy = math.max(1.0, ballRadius * 0.50 * shadowScale);

    canvas.drawOval(
      ui.Rect.fromCenter(
        center: shadowCenter,
        width: shadowRx * 2.0,
        height: shadowRy * 2.0,
      ),
      ui.Paint()
        ..color = ui.Color.from(
          alpha: shadowAlpha,
          red: 0.03,
          green: 0.06,
          blue: 0.04,
        ),
    );

    // 2. Motion trail — vividly color-coded during the on-ball Hitter's Eye flash!
    if (_trail.length >= 2) {
      for (var i = 0; i < _trail.length - 1; i++) {
        final tPos = _trail[i];
        if (!projection.isInFrontOfCamera(tPos.y)) {
          continue;
        }
        final frac = (i + 1) / _trail.length;
        final tScale = projection.scaleAt(tPos.y);
        final tRadius = (0.30 * tScale * frac).clamp(1.6, ballRadius * 1.10);
        final center = projection.projectVec3Offset(tPos);

        final trailColor = eyeColor != null
            ? ui.Color.from(
                alpha: (0.72 * frac * eye.intensity).clamp(0.08, 0.82),
                red: eyeColor.r,
                green: eyeColor.g,
                blue: eyeColor.b,
              )
            : ui.Color.from(
                alpha: 0.28 * frac,
                red: 1.0,
                green: 0.98,
                blue: 0.88,
              );

        canvas.drawCircle(center, tRadius, ui.Paint()..color = trailColor);
      }
    }

    final ballCenter = projection.projectVec3Offset(pos);

    // 3. Unmistakable on-ball Hitter's Eye neon flash & starburst directly on the baseball!
    if (eyeColor != null && eye.intensity > 0.0) {
      final glowRadius = math.max(16.0, ballRadius * (3.6 + 0.9 * eye.intensity));
      canvas.drawCircle(
        ballCenter,
        glowRadius,
        ui.Paint()
          ..shader = ui.Gradient.radial(
            ballCenter,
            glowRadius,
            [
              ui.Color.from(
                alpha: 0.95 * eye.intensity,
                red: eyeColor.r,
                green: eyeColor.g,
                blue: eyeColor.b,
              ),
              ui.Color.from(
                alpha: 0.55 * eye.intensity,
                red: eyeColor.r,
                green: eyeColor.g,
                blue: eyeColor.b,
              ),
              ui.Color.from(
                alpha: 0.0,
                red: eyeColor.r,
                green: eyeColor.g,
                blue: eyeColor.b,
              ),
            ],
            const [0.0, 0.45, 1.0],
          ),
      );

      // Crisp 4-point flash flare for instant pitch recognition out of the hand.
      final rayLen = math.max(14.0, ballRadius * (2.6 + 0.8 * eye.intensity));
      final rayPaint = ui.Paint()
        ..color = ui.Color.from(
          alpha: 0.86 * eye.intensity,
          red: 1.0,
          green: 1.0,
          blue: 1.0,
        )
        ..strokeWidth = math.max(1.8, ballRadius * 0.24)
        ..strokeCap = ui.StrokeCap.round;
      canvas.drawLine(
        ui.Offset(ballCenter.dx - rayLen, ballCenter.dy),
        ui.Offset(ballCenter.dx + rayLen, ballCenter.dy),
        rayPaint,
      );
      canvas.drawLine(
        ui.Offset(ballCenter.dx, ballCenter.dy - rayLen),
        ui.Offset(ballCenter.dx, ballCenter.dy + rayLen),
        rayPaint,
      );

      // Bright outer color-coded shock ring.
      canvas.drawCircle(
        ballCenter,
        math.max(9.0, ballRadius * 1.85),
        ui.Paint()
          ..color = ui.Color.from(
            alpha: 0.96 * eye.intensity,
            red: eyeColor.r,
            green: eyeColor.g,
            blue: eyeColor.b,
          )
          ..style = ui.PaintingStyle.stroke
          ..strokeWidth = math.max(2.2, ballRadius * 0.32),
      );
    }

    // 4. 32-bit shaded baseball sphere at (x, y, z).
    canvas.drawCircle(
      ballCenter,
      ballRadius + 1.0,
      ui.Paint()..color = const ui.Color(0xFF151A24),
    );

    final highlightCenter = ui.Offset(
      ballCenter.dx - ballRadius * 0.30,
      ballCenter.dy - ballRadius * 0.30,
    );
    canvas.drawCircle(
      ballCenter,
      ballRadius,
      ui.Paint()
        ..shader = ui.Gradient.radial(
          highlightCenter,
          ballRadius * 1.35,
          const [
            ui.Color(0xFFFFFFFF),
            ui.Color(0xFFF3F0E4),
            ui.Color(0xFFA7B0BE),
          ],
          const [0.0, 0.58, 1.0],
        ),
    );

    // Vivid on-ball color tint wash during active Hitter's Eye flash window.
    if (eyeColor != null && eye.intensity > 0.0) {
      canvas.drawCircle(
        ballCenter,
        ballRadius,
        ui.Paint()
          ..color = ui.Color.from(
            alpha: 0.52 * eye.intensity,
            red: eyeColor.r,
            green: eyeColor.g,
            blue: eyeColor.b,
          ),
      );
    }

    // Classic red seams rotating with spin.
    if (ballRadius >= 3.8) {
      final seamPaint = ui.Paint()
        ..color = const ui.Color(0xFFD62828)
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = math.max(1.0, ballRadius * 0.14);
      final seamOffset = math.sin(_spinPhase) * ballRadius * 0.25;
      canvas.drawArc(
        ui.Rect.fromCircle(
          center: ui.Offset(
            ballCenter.dx - ballRadius * 0.45 + seamOffset,
            ballCenter.dy,
          ),
          radius: ballRadius * 0.65,
        ),
        -0.75,
        1.5,
        false,
        seamPaint,
      );
      canvas.drawArc(
        ui.Rect.fromCircle(
          center: ui.Offset(
            ballCenter.dx + ballRadius * 0.45 + seamOffset,
            ballCenter.dy,
          ),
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
